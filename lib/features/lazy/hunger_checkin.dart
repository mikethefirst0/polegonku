import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:path_provider/path_provider.dart';

/// Чек-ин голода перед едой: шкала 1–10 + причина. Помогает отличать
/// физический голод от эмоционального (интуитивное/осознанное питание).
class CheckIn {
  final DateTime at;
  final int hunger;
  final String reason;
  const CheckIn(this.at, this.hunger, this.reason);

  Map<String, Object> toJson() => {
    'at': at.toIso8601String(),
    'h': hunger,
    'r': reason,
  };
  static CheckIn? tryParse(Object? j) {
    if (j is! Map) return null;
    final at = j['at'];
    final h = j['h'];
    final r = j['r'];
    if (at is! String || h is! int || h < 1 || h > 10 || r is! String) {
      return null;
    }
    final date = DateTime.tryParse(at);
    if (date == null) return null;
    return CheckIn(date, h, r);
  }

  static CheckIn fromJson(Map<String, dynamic> j) {
    final c = tryParse(j);
    if (c == null) throw const FormatException('Invalid check-in');
    return c;
  }
}

const checkInReasons = [
  'Голод',
  'Время по расписанию',
  'Скука',
  'Стресс',
  'Усталость',
  'Компания',
  'Вкусно выглядит',
];

class CheckInStore {
  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}${Platform.pathSeparator}${LazyData.checkInsFile}');
  }

  static Future<List<CheckIn>> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return [];
      final raw = jsonDecode(await f.readAsString());
      return [
        if (raw is List)
          for (final j in raw)
            if (CheckIn.tryParse(j) case final c?) c,
      ];
    } catch (_) {
      return [];
    }
  }

  static Future<void> add(CheckIn c) async {
    final f = await _file();
    await LazyData.queued(f.path, () async {
      final all = await load()
        ..add(c);
      final keep = all.length > 500 ? all.sublist(all.length - 500) : all;
      await LazyData.writeAtomic(
        f,
        jsonEncode([for (final c in keep) c.toJson()]),
      );
    });
    LazyData.notifyChanged();
  }
}

/// Доля «неголодных» поводов (голод ≤ 3 или причина не «Голод») за 14 дней.
double emotionalShare(List<CheckIn> items, {DateTime? now}) {
  final from = (now ?? DateTime.now()).subtract(const Duration(days: 14));
  final recent = items.where((c) => c.at.isAfter(from)).toList();
  if (recent.isEmpty) return 0;
  final e = recent.where(
    (c) =>
        c.hunger <= 3 ||
        (c.reason != 'Голод' && c.reason != 'Время по расписанию'),
  );
  return e.length / recent.length;
}

/// Пауза перед едой «не от голода»: не запрет, а время проверить желание.
const pauseSeconds = 600;

String formatCountdown(int seconds) =>
    '${seconds ~/ 60}:${(seconds % 60).toString().padLeft(2, '0')}';

class _PauseCard extends StatelessWidget {
  final int left;
  final VoidCallback onStop;
  const _PauseCard({required this.left, required this.onStop});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('Пауза', style: t.labelLarge),
            Text(
              formatCountdown(left),
              style: t.displaySmall?.copyWith(
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
            const SizedBox(height: 8),
            const Text(
              'Пока идёт время: выпейте воды, пройдитесь по комнате или '
              'напишите кому-нибудь. Еда никуда не денется.',
            ),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: onStop,
                child: const Text('Остановить'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PauseDoneCard extends StatelessWidget {
  const _PauseDoneCard();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.check_circle_outline, color: scheme.primary),
            const SizedBox(width: 12),
            const Expanded(
              child: Text(
                'Пауза закончилась. Если всё ещё хочется — ешьте спокойно: '
                'это осознанный выбор, а не срыв.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class HungerCheckInPage extends StatefulWidget {
  /// Источник времени; в тестах подменяется.
  final DateTime Function() now;
  const HungerCheckInPage({super.key, this.now = DateTime.now});

  @override
  State<HungerCheckInPage> createState() => _HungerCheckInPageState();
}

class _HungerCheckInPageState extends State<HungerCheckInPage> {
  double _hunger = 5;
  String _reason = checkInReasons.first;
  List<CheckIn> _items = [];
  Timer? _timer;
  DateTime? _pauseEnd;
  int _left = 0;
  bool _pauseDone = false;

  void _startPause() {
    _timer?.cancel();
    setState(() {
      _pauseEnd = widget.now().add(const Duration(seconds: pauseSeconds));
      _left = pauseSeconds;
      _pauseDone = false;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (_) => _tick());
  }

  void _tick() {
    final end = _pauseEnd;
    if (end == null || !mounted) return;
    // Считаем от времени окончания: так пауза не сбивается, пока приложение свёрнуто.
    final left = end.difference(widget.now()).inSeconds;
    if (left <= 0) {
      _timer?.cancel();
      setState(() {
        _pauseEnd = null;
        _left = 0;
        _pauseDone = true;
      });
    } else {
      setState(() => _left = left);
    }
  }

  void _stopPause() {
    _timer?.cancel();
    setState(() {
      _pauseEnd = null;
      _left = 0;
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  void initState() {
    super.initState();
    CheckInStore.load().then(
      (v) => mounted ? setState(() => _items = v) : null,
    );
  }

  String get _hint {
    final h = _hunger.round();
    if (h <= 3)
      return 'Похоже, тело не голодно. Попробуйте подождать 10 минут, выпить воды или сделать что-то приятное — если желание останется, ешьте спокойно.';
    if (h <= 6)
      return 'Умеренный голод — хорошее время поесть. Начните с белка и овощей.';
    return 'Сильный голод. Ешьте не откладывая и медленно: сильный голод толкает к перееданию.';
  }

  Future<void> _save() async {
    final c = CheckIn(DateTime.now(), _hunger.round(), _reason);
    await CheckInStore.add(c);
    if (!mounted) return;
    setState(() => _items = [..._items, c]);
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Записано. Приятного аппетита.')),
    );
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final share = emotionalShare(_items);
    final recent = _items.reversed.take(10).toList();
    return Scaffold(
      appBar: AppBar(title: const Text('Я голоден?')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Text(
            'Насколько вы голодны: ${_hunger.round()} из 10',
            style: t.titleMedium,
          ),
          Slider(
            value: _hunger,
            min: 1,
            max: 10,
            divisions: 9,
            label: '${_hunger.round()}',
            onChanged: (v) => setState(() => _hunger = v),
          ),
          Text(_hint),
          if (_pauseEnd != null) ...[
            const SizedBox(height: 12),
            _PauseCard(left: _left, onStop: _stopPause),
          ] else if (_pauseDone) ...[
            const SizedBox(height: 12),
            const _PauseDoneCard(),
          ] else if (_hunger.round() <= 3) ...[
            const SizedBox(height: 8),
            Align(
              alignment: AlignmentDirectional.centerStart,
              child: OutlinedButton.icon(
                onPressed: _startPause,
                icon: const Icon(Icons.timer_outlined),
                label: const Text('Пауза 10 минут'),
              ),
            ),
          ],
          const SizedBox(height: 16),
          Text('Что подталкивает поесть?', style: t.titleMedium),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final r in checkInReasons)
                ChoiceChip(
                  label: Text(r),
                  selected: _reason == r,
                  onSelected: (_) => setState(() => _reason = r),
                ),
            ],
          ),
          const SizedBox(height: 16),
          FilledButton.icon(
            onPressed: _save,
            icon: const Icon(Icons.check),
            label: const Text('Отметить'),
          ),
          if (_items.length >= 5) ...[
            const SizedBox(height: 24),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Text(
                  'За 14 дней ${(share * 100).round()} % приёмов пищи были без сильного голода. '
                  '${share > 0.4 ? 'Это частый сценарий: эмоциональное питание лечится не запретами, а другими способами справляться со скукой и стрессом. Посмотрите раздел «Поддержка».' : 'Вы в основном едите по голоду — отлично.'}',
                ),
              ),
            ),
          ],
          if (recent.isNotEmpty) ...[
            const SizedBox(height: 16),
            Text('Последние отметки', style: t.titleSmall),
            for (final c in recent)
              ListTile(
                dense: true,
                contentPadding: EdgeInsets.zero,
                leading: CircleAvatar(radius: 14, child: Text('${c.hunger}')),
                title: Text(c.reason),
                trailing: Text(DateFormat('d.MM HH:mm').format(c.at)),
              ),
          ],
        ],
      ),
    );
  }
}
