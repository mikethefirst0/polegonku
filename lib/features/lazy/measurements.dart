import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// «Замеры»: обхват талии как вторая метрика и напоминание о взвешивании.
class WaistEntry {
  final DateTime date;
  final double cm;
  const WaistEntry(this.date, this.cm);

  Map<String, Object> toJson() => {'d': dayKey(date), 'cm': cm};

  static WaistEntry? fromJson(Object? j) {
    if (j is! Map) return null;
    final d = DateTime.tryParse('${j['d']}');
    final cm = j['cm'];
    if (d == null || cm is! num) return null;
    return WaistEntry(d, cm.toDouble());
  }
}

const waistMinCm = 40.0;
const waistMaxCm = 200.0;

/// Разбирает ввод «92», «92,5» или «92.5»; null — если это не обхват талии.
double? parseWaist(String input) {
  final v = double.tryParse(input.trim().replaceAll(',', '.'));
  if (v == null || v < waistMinCm || v > waistMaxCm) return null;
  return (v * 10).round() / 10;
}

List<WaistEntry> waistFromJson(Object? raw) {
  final out = <WaistEntry>[
    if (raw is List)
      for (final j in raw)
        if (WaistEntry.fromJson(j) case final e?) e,
  ];
  out.sort((a, b) => a.date.compareTo(b.date));
  return out;
}

/// Один замер на день: новый замер за тот же день заменяет прежний.
List<WaistEntry> addWaist(List<WaistEntry> items, WaistEntry entry) {
  final key = dayKey(entry.date);
  return [
    for (final e in items)
      if (dayKey(e.date) != key) e,
    entry,
  ]..sort((a, b) => a.date.compareTo(b.date));
}

/// Убирает замер за тот же день, что у [entry]; остальные и порядок остаются.
List<WaistEntry> removeWaist(List<WaistEntry> items, WaistEntry entry) {
  final key = dayKey(entry.date);
  return [
    for (final e in items)
      if (dayKey(e.date) != key) e,
  ];
}

/// Категории NICE NG246 (рекомендация 1.9.14) по отношению талии к росту.
enum WaistRisk { belowRange, healthy, increased, high }

double? waistToHeight(double? waistCm, double? heightCm) {
  if (waistCm == null || heightCm == null || heightCm < 100) return null;
  return waistCm / heightCm;
}

WaistRisk waistRisk(double ratio) {
  if (ratio < 0.4) return WaistRisk.belowRange;
  if (ratio < 0.5) return WaistRisk.healthy;
  if (ratio < 0.6) return WaistRisk.increased;
  return WaistRisk.high;
}

String waistRiskText(S s, WaistRisk risk) => switch (risk) {
  WaistRisk.belowRange => s.lazyWaistRiskBelowRange,
  WaistRisk.healthy => s.lazyWaistRiskHealthy,
  WaistRisk.increased => s.lazyWaistRiskIncreased,
  WaistRisk.high => s.lazyWaistRiskHigh,
};

String _num(String locale, double value, int digits) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: digits,
    ).format(value);

class MeasurementsPage extends StatefulWidget {
  const MeasurementsPage({super.key});

  @override
  State<MeasurementsPage> createState() => _MeasurementsPageState();
}

class _MeasurementsPageState extends State<MeasurementsPage> {
  List<WaistEntry> _waist = [];
  double? _heightCm;
  bool _remind = false;
  int _hour = 7;
  int _minute = 30;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final data = await LazyStore.read();
    if (!mounted) return;
    final r = data['weighReminder'];
    setState(() {
      _waist = waistFromJson(data['waist']);
      if (r is Map) {
        _remind = r['on'] == true;
        _hour = storedInt(r['h'], min: 0, max: 23) ?? _hour;
        _minute = storedInt(r['m'], min: 0, max: 59) ?? _minute;
      }
    });
    try {
      final user = await locator<GetUserUsecase>().getUserData();
      if (mounted) setState(() => _heightCm = user.heightCM);
    } catch (_) {
      // Рост неизвестен — показываем только сантиметры.
    }
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _addWaist() async {
    final cm = await showDialog<double>(
      context: context,
      builder: (_) =>
          WaistDialog(initial: _waist.isEmpty ? null : _waist.last.cm),
    );
    if (cm == null) return;
    await _saveWaist(addWaist(_waist, WaistEntry(DateTime.now(), cm)));
  }

  Future<void> _saveWaist(List<WaistEntry> next) async {
    setState(() => _waist = next);
    await LazyStore.update(
      (d) => d['waist'] = [for (final e in next) e.toJson()],
    );
    LazyData.notifyChanged();
  }

  /// Удаляет замер и предлагает вернуть его из снекбара: одно случайное
  /// касание не должно стоить записи.
  Future<void> _deleteWaist(WaistEntry entry) async {
    final next = removeWaist(_waist, entry);
    if (next.length == _waist.length) return;
    final s = S.of(context);
    await _saveWaist(next);
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        SnackBar(
          content: Text(s.lazyWaistDeleted),
          action: SnackBarAction(
            label: s.lazyWaistUndo,
            onPressed: () => _restoreWaist(entry),
          ),
        ),
      );
  }

  Future<void> _restoreWaist(WaistEntry entry) async {
    if (!mounted) return;
    await _saveWaist(addWaist(_waist, entry));
  }

  Future<void> _applyReminder({bool? on, TimeOfDay? time}) async {
    final s = S.of(context);
    final enable = on ?? _remind;
    final h = time?.hour ?? _hour;
    final m = time?.minute ?? _minute;
    setState(() => _busy = true);
    var applied = enable;
    try {
      final service = locator<NotificationService>();
      if (enable) {
        if (await service.requestPermission()) {
          await service.scheduleWeighReminder(
            hour: h,
            minute: m,
            title: s.lazyWeighReminderNotificationTitle,
            body: s.lazyWeighReminderNotificationBody,
            channelName: s.lazyWeighReminderChannelName,
            channelDescription: s.lazyWeighReminderChannelDescription,
          );
        } else {
          applied = false;
          _toast(s.lazyMeasurementsNotificationsDenied);
        }
      } else {
        await service.cancelWeighReminder();
      }
    } catch (_) {
      applied = false;
      _toast(s.lazyMeasurementsReminderFailed);
    }
    await LazyStore.update(
      (d) => d['weighReminder'] = {'on': applied, 'h': h, 'm': m},
    );
    if (!mounted) return;
    setState(() {
      _remind = applied;
      _hour = h;
      _minute = m;
      _busy = false;
    });
  }

  Future<void> _pickTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay(hour: _hour, minute: _minute),
    );
    if (picked != null) await _applyReminder(time: picked);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final time = '$_hour:${_minute.toString().padLeft(2, '0')}';
    return Scaffold(
      appBar: AppBar(title: Text(s.lazyMeasurementsTitle)),
      body: Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 720),
          child: ListView(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
            children: [
              Card(
                margin: EdgeInsets.zero,
                child: Column(
                  children: [
                    SwitchListTile(
                      secondary: const Icon(Icons.alarm),
                      title: Text(s.lazyMeasurementsReminderTitle),
                      subtitle: Text(
                        _remind
                            ? s.lazyMeasurementsReminderDaily(time)
                            : s.lazyMeasurementsReminderQuiet,
                      ),
                      value: _remind,
                      onChanged: _busy ? null : (v) => _applyReminder(on: v),
                    ),
                    if (_remind)
                      ListTile(
                        leading: const Icon(Icons.schedule),
                        title: Text(s.lazyMeasurementsTimeLabel),
                        trailing: Text(
                          time,
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        onTap: _busy ? null : _pickTime,
                      ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              WaistCard(
                entries: _waist,
                heightCm: _heightCm,
                onAdd: _addWaist,
                onDelete: _deleteWaist,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Карточка талии без загрузки данных — удобно тестировать.
class WaistCard extends StatelessWidget {
  final List<WaistEntry> entries;
  final double? heightCm;
  final VoidCallback onAdd;

  /// Удаление замера из истории; null — история без кнопок удаления.
  final ValueChanged<WaistEntry>? onDelete;
  const WaistCard({
    super.key,
    required this.entries,
    required this.heightCm,
    required this.onAdd,
    this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final muted = t.bodySmall?.copyWith(color: scheme.onSurfaceVariant);
    final last = entries.isEmpty ? null : entries.last;
    final ratio = waistToHeight(last?.cm, heightCm);
    final delta = entries.length < 2 ? null : last!.cm - entries.first.cm;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.lazyWaistCardTitle, style: t.titleMedium),
            const SizedBox(height: 8),
            if (last == null)
              Text(s.lazyWaistEmptyHint)
            else ...[
              Text(
                '${_num(s.localeName, last.cm, 1)} ${s.lazyWaistUnit}',
                style: t.headlineMedium,
              ),
              if (delta != null)
                Text(
                  delta.abs() < 0.05
                      ? s.lazyWaistNoChange
                      : s.lazyWaistDelta(
                          '${delta < 0 ? '−' : '+'}${_num(s.localeName, delta.abs(), 1)}',
                        ),
                ),
              if (ratio != null) ...[
                const SizedBox(height: 12),
                _RatioBar(ratio: ratio),
                // Подпись стоит у начала своего отрезка шкалы.
                Row(
                  children: [
                    for (final mark in const [0.4, 0.5, 0.6])
                      Expanded(
                        child: Text(
                          _num(s.localeName, mark, 1),
                          style: muted,
                          maxLines: 1,
                          softWrap: false,
                          overflow: TextOverflow.clip,
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 8),
                Text(
                  s.lazyWaistRatioLine(
                    _num(s.localeName, ratio, 2),
                    waistRiskText(s, waistRisk(ratio)),
                  ),
                ),
              ],
            ],
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              child: OutlinedButton.icon(
                onPressed: onAdd,
                icon: const Icon(Icons.straighten),
                label: Text(s.lazyWaistAdd),
              ),
            ),
            const SizedBox(height: 12),
            Text(s.lazyWaistHowTo, style: muted),
            const SizedBox(height: 6),
            Text(s.lazyWaistNiceDisclaimer, style: muted),
            if (entries.isNotEmpty) ...[
              const SizedBox(height: 12),
              Text(s.lazyWaistHistoryTitle, style: t.titleSmall),
              for (final e in entries.reversed.take(8))
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 4),
                  child: Row(
                    children: [
                      Expanded(
                        child: Text(
                          MaterialLocalizations.of(
                            context,
                          ).formatCompactDate(e.date),
                          style: muted,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      const SizedBox(width: 8),
                      Text(
                        '${_num(s.localeName, e.cm, 1)} ${s.lazyWaistUnit}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      if (onDelete != null)
                        Semantics(
                          identifier: 'waist-history-delete-${dayKey(e.date)}',
                          child: IconButton(
                            // Явные 48 dp: у M3-кнопки по умолчанию 40 dp.
                            style: IconButton.styleFrom(
                              minimumSize: const Size(48, 48),
                            ),
                            tooltip: s.lazyWaistDelete,
                            onPressed: () => onDelete!(e),
                            icon: Icon(
                              Icons.delete_outline,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Шкала 0,4–0,7 с отметкой текущего отношения и границами 0,5 и 0,6.
class _RatioBar extends StatelessWidget {
  final double ratio;
  const _RatioBar({required this.ratio});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const min = 0.4;
    const max = 0.7;
    final pos = ((ratio - min) / (max - min)).clamp(0.0, 1.0);
    final s = S.of(context);
    return Semantics(
      label: s.lazyWaistRatioSemantics(_num(s.localeName, ratio, 2)),
      child: SizedBox(
        height: 22,
        child: LayoutBuilder(
          builder: (context, c) {
            final w = c.maxWidth;
            return Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  top: 7,
                  bottom: 7,
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(4),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: ColoredBox(color: scheme.primary)),
                        Expanded(child: ColoredBox(color: scheme.tertiary)),
                        Expanded(child: ColoredBox(color: scheme.error)),
                      ],
                    ),
                  ),
                ),
                Positioned(
                  left: (pos * w - 3).clamp(0.0, w - 6),
                  top: 0,
                  bottom: 0,
                  child: Container(
                    width: 6,
                    decoration: BoxDecoration(
                      color: scheme.onSurface,
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: scheme.surface, width: 1),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class WaistDialog extends StatefulWidget {
  final double? initial;
  const WaistDialog({super.key, this.initial});

  @override
  State<WaistDialog> createState() => _WaistDialogState();
}

class _WaistDialogState extends State<WaistDialog> {
  final _controller = TextEditingController();
  bool _seeded = false;
  String? _error;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_seeded) return;
    _seeded = true;
    final initial = widget.initial;
    if (initial != null) {
      _controller.text = _num(S.of(context).localeName, initial, 1);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _submit() {
    final s = S.of(context);
    final cm = parseWaist(_controller.text);
    if (cm == null) {
      setState(
        () => _error = s.lazyWaistRangeError(
          waistMinCm.round(),
          waistMaxCm.round(),
        ),
      );
      return;
    }
    Navigator.pop(context, cm);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    return AlertDialog(
      title: Text(s.lazyWaistCardTitle),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        inputFormatters: [
          FilteringTextInputFormatter.allow(RegExp(r'[0-9.,]')),
          LengthLimitingTextInputFormatter(5),
        ],
        decoration: InputDecoration(
          suffixText: s.lazyWaistUnit,
          errorText: _error,
        ),
        onSubmitted: (_) => _submit(),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: Text(s.lazyMeasurementsCancelLabel),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(s.lazyMeasurementsSaveLabel),
        ),
      ],
    );
  }
}
