import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/features/lazy/steps.dart';
import 'package:opennutritracker/features/lazy/steps_health.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/lazy/weight_health.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Микроактивности (NEAT) для сидячей работы и жизни дома.
class MicroActivity {
  final String title;
  final String how;
  final String where;
  const MicroActivity(this.title, this.how, this.where);
}

String _num(String locale, double value, int digits) =>
    NumberFormat.decimalPatternDigits(
      locale: locale,
      decimalDigits: digits,
    ).format(value);

List<MicroActivity> microActivities(S s) => [
  MicroActivity(
    s.lazyMovementStandTitle,
    s.lazyMovementStandHow,
    s.lazyMovementStandWhere,
  ),
  MicroActivity(
    s.lazyMovementCallsTitle,
    s.lazyMovementCallsHow,
    s.lazyMovementCallsWhere,
  ),
  MicroActivity(
    s.lazyMovementPostMealTitle,
    s.lazyMovementPostMealHow,
    s.lazyMovementPostMealWhere,
  ),
  MicroActivity(
    s.lazyMovementSquatsTitle,
    s.lazyMovementSquatsHow,
    s.lazyMovementSquatsWhere,
  ),
  MicroActivity(
    s.lazyMovementStairsTitle,
    s.lazyMovementStairsHow,
    s.lazyMovementStairsWhere,
  ),
  MicroActivity(
    s.lazyMovementStandingTitle,
    s.lazyMovementStandingHow,
    s.lazyMovementStandingWhere,
  ),
  MicroActivity(
    s.lazyMovementDeskTitle,
    s.lazyMovementDeskHow,
    s.lazyMovementDeskWhere,
  ),
  MicroActivity(
    s.lazyMovementAudiobookTitle,
    s.lazyMovementAudiobookHow,
    s.lazyMovementAudiobookWhere,
  ),
  MicroActivity(
    s.lazyMovementCleaningTitle,
    s.lazyMovementCleaningHow,
    s.lazyMovementCleaningWhere,
  ),
  MicroActivity(
    s.lazyMovementGoalStepsTitle,
    s.lazyMovementGoalStepsHow,
    s.lazyMovementGoalStepsWhere,
  ),
];

/// Часы, в которые приходит напоминание: от [start] до [end] включительно
/// с шагом [every] часов. Пустой список, если интервал задан неверно.
List<int> moveReminderHours(int start, int end, int every) {
  if (every < 1 || start < 0 || end > 23 || start > end) return const [];
  return [for (var h = start; h <= end; h += every) h];
}

/// Текст напоминания: каждый час — другая микроактивность.
String moveReminderBody(S s, int hour) {
  final list = microActivities(s);
  final a = list[hour % list.length];
  return '${a.title}. ${a.how}.';
}

class MicroActivitiesPage extends StatefulWidget {
  /// Необязательные источник шагов, источник веса, сохранение веса и часы
  /// для тестов; в приложении используются Health Connect и системное время.
  final StepsHealth? stepsHealth;
  final WeightHealth? weightHealth;
  final Future<void> Function(DateTime day, double kilograms)? saveWeight;
  final DateTime Function()? now;

  const MicroActivitiesPage({
    super.key,
    this.stepsHealth,
    this.weightHealth,
    this.saveWeight,
    this.now,
  });

  @override
  State<MicroActivitiesPage> createState() => _MicroActivitiesPageState();
}

class _MicroActivitiesPageState extends State<MicroActivitiesPage> {
  bool _enabled = false;
  int _start = 10;
  int _end = 19;
  int _every = 1;
  bool _busy = false;

  late final StepsHealth _stepsHealth;
  late final DateTime Function() _now;
  bool _stepsLoading = false;
  bool _stepsLoaded = false;
  bool _stepsDenied = false;
  bool _stepsUnavailable = false;
  bool _stepsFailed = false;
  List<({DateTime day, int steps})> _stepDays = const [];

  late final WeightHealth _weightHealth;
  late final Future<void> Function(DateTime day, double kilograms) _saveWeight;
  bool _weightLoading = false;
  bool _weightLoaded = false;
  bool _weightDenied = false;
  bool _weightUnavailable = false;
  bool _weightFailed = false;
  bool _weightSaving = false;
  bool _weightSaved = false;
  LatestWeight? _latestWeight;

  @override
  void initState() {
    super.initState();
    _stepsHealth = widget.stepsHealth ?? HealthConnectStepsHealth();
    _weightHealth = widget.weightHealth ?? HealthConnectWeightHealth();
    _saveWeight = widget.saveWeight ?? saveImportedWeight;
    _now = widget.now ?? DateTime.now;
    LazyStore.read().then((data) {
      final m = data['move'];
      if (!mounted || m is! Map) return;
      setState(() {
        _enabled = m['on'] == true;
        _start = storedInt(m['start'], min: 0, max: 23) ?? _start;
        _end = storedInt(m['end'], min: 0, max: 23) ?? _end;
        _every = storedInt(m['every'], min: 1, max: 23) ?? _every;
      });
    });
  }

  Future<void> _apply({bool? enabled, int? start, int? end, int? every}) async {
    final s = S.of(context);
    final on = enabled ?? _enabled;
    var from = start ?? _start;
    var to = end ?? _end;
    if (from > to) {
      if (start != null) {
        to = from;
      } else {
        from = to;
      }
    }
    final step = every ?? _every;
    setState(() => _busy = true);
    var applied = on;
    try {
      final service = locator<NotificationService>();
      if (on) {
        final granted = await service.requestPermission();
        if (granted) {
          await service.scheduleMoveReminders(
            hours: moveReminderHours(from, to, step),
            title: s.lazyMovementNotificationTitle,
            bodyFor: (hour) => moveReminderBody(s, hour),
            channelName: s.lazyMovementChannelName,
            channelDescription: s.lazyMovementChannelDescription,
          );
        } else {
          applied = false;
          _toast(s.lazyMeasurementsNotificationsDenied);
        }
      } else {
        await service.cancelMoveReminders();
      }
    } catch (_) {
      applied = false;
      _toast(s.lazyMovementReminderFailed);
    }
    await LazyStore.update(
      (d) =>
          d['move'] = {'on': applied, 'start': from, 'end': to, 'every': step},
    );
    if (!mounted) return;
    setState(() {
      _enabled = applied;
      _start = from;
      _end = to;
      _every = step;
      _busy = false;
    });
  }

  void _toast(String text) {
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(text)));
  }

  /// Запрашивает доступ и читает шаги только по нажатию кнопки.
  ///
  /// Любая ошибка остаётся внутри карточки и не мешает напоминаниям и
  /// остальному экрану: нет Health Connect — нейтральное сообщение,
  /// отказ или ошибка чтения — возможность повторить.
  Future<void> _loadSteps() async {
    if (_stepsLoading) return;
    setState(() {
      _stepsLoading = true;
      _stepsDenied = false;
      _stepsUnavailable = false;
      _stepsFailed = false;
    });

    var denied = false;
    var unavailable = false;
    var failed = false;
    var days = const <({DateTime day, int steps})>[];
    try {
      final granted = await _stepsHealth.requestPermission();
      if (!mounted) return;
      if (!granted) {
        denied = true;
      } else {
        final now = _now();
        final from = weekStartOf(now);
        final to = DateTime(now.year, now.month, now.day + 1);
        days = await _stepsHealth.readDailySteps(from: from, to: to);
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission_denied') {
        denied = true;
      } else if (e.code == 'health_connect_unavailable') {
        unavailable = true;
      } else {
        failed = true;
      }
    } on MissingPluginException {
      if (!mounted) return;
      unavailable = true;
    } catch (_) {
      if (!mounted) return;
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _stepsLoading = false;
      _stepsDenied = denied;
      _stepsUnavailable = unavailable;
      _stepsFailed = failed;
      if (!denied && !unavailable && !failed) {
        _stepDays = days;
        _stepsLoaded = true;
      }
    });
  }

  /// Запрашивает доступ и читает последний вес только по нажатию кнопки.
  ///
  /// Зеркалит [_loadSteps]: любая ошибка остаётся внутри карточки, доступ
  /// спрашивается только по нажатию, а диапазон — последние 90 дней.
  Future<void> _loadWeight() async {
    if (_weightLoading) return;
    setState(() {
      _weightLoading = true;
      _weightDenied = false;
      _weightUnavailable = false;
      _weightFailed = false;
      _weightSaved = false;
    });

    var denied = false;
    var unavailable = false;
    var failed = false;
    LatestWeight? latest;
    try {
      final granted = await _weightHealth.requestPermission();
      if (!mounted) return;
      if (!granted) {
        denied = true;
      } else {
        final now = _now();
        final from = DateTime(now.year, now.month, now.day - 90);
        final to = DateTime(now.year, now.month, now.day + 1);
        latest = await _weightHealth.readLatestWeight(from: from, to: to);
      }
    } on PlatformException catch (e) {
      if (!mounted) return;
      if (e.code == 'permission_denied') {
        denied = true;
      } else if (e.code == 'health_connect_unavailable') {
        unavailable = true;
      } else {
        failed = true;
      }
    } on MissingPluginException {
      if (!mounted) return;
      unavailable = true;
    } catch (_) {
      if (!mounted) return;
      failed = true;
    }
    if (!mounted) return;
    setState(() {
      _weightLoading = false;
      _weightDenied = denied;
      _weightUnavailable = unavailable;
      _weightFailed = failed;
      if (!denied && !unavailable && !failed) {
        _latestWeight = latest;
        _weightLoaded = true;
      }
    });
  }

  /// Записывает показанный вес в дневник на день замера.
  Future<void> _storeLatestWeight() async {
    final latest = _latestWeight;
    if (latest == null || _weightSaving || _weightSaved) return;
    final s = S.of(context);
    setState(() => _weightSaving = true);
    var saved = false;
    try {
      await _saveWeight(latest.time, latest.kilograms);
      saved = true;
    } catch (_) {
      saved = false;
    }
    if (!mounted) return;
    setState(() {
      _weightSaving = false;
      _weightSaved = saved;
    });
    _toast(
      saved
          ? s.lazyMovementWeightSavedToast
          : s.lazyMovementWeightSaveFailedToast,
    );
  }

  Widget _weightCard(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('weight-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.monitor_weight_outlined,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.lazyMovementWeightTitle,
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._weightContent(theme, s),
          ],
        ),
      ),
    );
  }

  List<Widget> _weightContent(ThemeData theme, S s) {
    if (_weightLoading) {
      return [
        Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(s.lazyMovementWeightLoading)),
          ],
        ),
      ];
    }
    if (_weightDenied) {
      return [
        Text(s.lazyMovementWeightDenied),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-allow',
          child: OutlinedButton(
            onPressed: _loadWeight,
            child: Text(s.lazyMovementAllow),
          ),
        ),
      ];
    }
    if (_weightUnavailable) {
      return [
        Text(s.lazyMovementWeightUnavailable),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-retry',
          child: OutlinedButton(
            onPressed: _loadWeight,
            child: Text(s.lazyMovementRetry),
          ),
        ),
      ];
    }
    if (_weightFailed) {
      return [
        Text(s.lazyMovementWeightFailed),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-retry',
          child: OutlinedButton(
            onPressed: _loadWeight,
            child: Text(s.lazyMovementRetry),
          ),
        ),
      ];
    }
    if (!_weightLoaded) {
      return [
        Text(
          s.lazyMovementWeightIntro,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-show',
          child: FilledButton.tonal(
            onPressed: _loadWeight,
            child: Text(s.lazyMovementWeightShow),
          ),
        ),
      ];
    }

    final latest = _latestWeight;
    if (latest == null) {
      return [
        Text(s.lazyMovementWeightEmpty),
        const SizedBox(height: 4),
        Text(
          s.lazyMovementWeightEmptyHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-refresh',
          child: TextButton.icon(
            onPressed: _loadWeight,
            icon: const Icon(Icons.refresh),
            label: Text(s.lazyMovementRefresh),
          ),
        ),
      ];
    }

    final kg = s.lazyTrendKg(_num(s.localeName, latest.kilograms, 1));
    final date = MaterialLocalizations.of(
      context,
    ).formatCompactDate(latest.time);
    return [
      Text(kg, style: theme.textTheme.headlineSmall),
      const SizedBox(height: 2),
      Text(
        s.lazyMovementWeightLastWeigh(date),
        style: theme.textTheme.bodySmall?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
      const SizedBox(height: 8),
      if (_weightSaved)
        Row(
          children: [
            Icon(
              Icons.check_circle_outline,
              size: 20,
              color: theme.colorScheme.primary,
            ),
            const SizedBox(width: 8),
            Expanded(child: Text(s.lazyMovementWeightSaved)),
          ],
        )
      else
        Semantics(
          identifier: 'movement-weight-save',
          child: FilledButton.tonal(
            onPressed: _weightSaving ? null : _storeLatestWeight,
            child: Text(
              _weightSaving
                  ? s.lazyMovementWeightSaving
                  : s.lazyMovementWeightSave,
            ),
          ),
        ),
      const SizedBox(height: 4),
      Semantics(
        identifier: 'movement-weight-refresh',
        child: TextButton.icon(
          onPressed: _loadWeight,
          icon: const Icon(Icons.refresh),
          label: Text(s.lazyMovementRefresh),
        ),
      ),
    ];
  }

  Widget _stepsCard(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    return Card(
      key: const ValueKey('steps-card'),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(Icons.directions_walk, color: theme.colorScheme.primary),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    s.lazyMovementStepsTitle,
                    style: theme.textTheme.titleMedium,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._stepsContent(theme, s),
          ],
        ),
      ),
    );
  }

  List<Widget> _stepsContent(ThemeData theme, S s) {
    if (_stepsLoading) {
      return [
        Row(
          children: [
            const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            const SizedBox(width: 12),
            Expanded(child: Text(s.lazyMovementStepsLoading)),
          ],
        ),
      ];
    }
    if (_stepsDenied) {
      return [
        Text(s.lazyMovementStepsDenied),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-allow',
          child: OutlinedButton(
            onPressed: _loadSteps,
            child: Text(s.lazyMovementAllow),
          ),
        ),
      ];
    }
    if (_stepsUnavailable) {
      return [
        Text(s.lazyMovementStepsUnavailable),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-retry',
          child: OutlinedButton(
            onPressed: _loadSteps,
            child: Text(s.lazyMovementRetry),
          ),
        ),
      ];
    }
    if (_stepsFailed) {
      return [
        Text(s.lazyMovementStepsFailed),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-retry',
          child: OutlinedButton(
            onPressed: _loadSteps,
            child: Text(s.lazyMovementRetry),
          ),
        ),
      ];
    }
    if (!_stepsLoaded) {
      return [
        Text(
          s.lazyMovementStepsIntro,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-show',
          child: FilledButton.tonal(
            onPressed: _loadSteps,
            child: Text(s.lazyMovementStepsShow),
          ),
        ),
      ];
    }

    final now = _now();
    final today = stepsOnDay(_stepDays, now);
    final week = stepsThisWeek(_stepDays, now: now);
    if (today == 0 && week == 0) {
      return [
        Text(s.lazyMovementStepsEmpty),
        const SizedBox(height: 4),
        Text(
          s.lazyMovementStepsEmptyHint,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-refresh',
          child: TextButton.icon(
            onPressed: _loadSteps,
            icon: const Icon(Icons.refresh),
            label: Text(s.lazyMovementRefresh),
          ),
        ),
      ];
    }
    return [
      Wrap(
        spacing: 24,
        runSpacing: 12,
        children: [
          _StepCount(label: s.lazyMovementStepsToday, value: today),
          _StepCount(label: s.lazyMovementStepsWeek, value: week),
        ],
      ),
      const SizedBox(height: 4),
      Semantics(
        identifier: 'movement-steps-refresh',
        child: TextButton.icon(
          onPressed: _loadSteps,
          icon: const Icon(Icons.refresh),
          label: Text(s.lazyMovementRefresh),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final count = moveReminderHours(_start, _end, _every).length;
    return Scaffold(
      appBar: AppBar(title: Text(s.lazyMovementTitle)),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
          if (_stepsHealth.isSupported) _stepsCard(context),
          if (_weightHealth.isSupported) _weightCard(context),
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  secondary: const Icon(Icons.notifications_active_outlined),
                  title: Text(s.lazyMovementReminderSwitch),
                  subtitle: Text(
                    _enabled
                        ? s.lazyMovementReminderSummary(count, _start, _end)
                        : s.lazyMovementReminderQuiet,
                  ),
                  value: _enabled,
                  onChanged: _busy ? null : (v) => _apply(enabled: v),
                ),
                if (_enabled)
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                    child: Wrap(
                      spacing: 12,
                      runSpacing: 8,
                      children: [
                        _HourMenu(
                          id: 'from',
                          label: s.lazyMovementFrom,
                          value: _start,
                          onChanged: _busy ? null : (v) => _apply(start: v),
                        ),
                        _HourMenu(
                          id: 'to',
                          label: s.lazyMovementTo,
                          value: _end,
                          onChanged: _busy ? null : (v) => _apply(end: v),
                        ),
                        DropdownMenu<int>(
                          width: 150,
                          label: Text(s.lazyMovementEveryLabel),
                          initialSelection: _every,
                          enabled: !_busy,
                          onSelected: (v) =>
                              v == null ? null : _apply(every: v),
                          dropdownMenuEntries: [
                            DropdownMenuEntry(
                              value: 1,
                              label: s.lazyMovementEveryHour,
                            ),
                            DropdownMenuEntry(
                              value: 2,
                              label: s.lazyMovementEvery2Hours,
                            ),
                            DropdownMenuEntry(
                              value: 3,
                              label: s.lazyMovementEvery3Hours,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(s.lazyMovementIntro),
          ),
          for (final a in microActivities(s))
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const Icon(Icons.directions_walk),
                title: Text(a.title),
                subtitle: Text('${a.how}\n${a.where}'),
                isThreeLine: true,
              ),
            ),
        ],
      ),
    );
  }
}

class _StepCount extends StatelessWidget {
  final String label;
  final int value;
  const _StepCount({required this.label, required this.value});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final theme = Theme.of(context);
    final count = s.lazyMovementStepsCount(value);
    return Semantics(
      label: '$label: $count',
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(count, style: theme.textTheme.titleMedium),
          ],
        ),
      ),
    );
  }
}

class _HourMenu extends StatelessWidget {
  final String id;
  final String label;
  final int value;
  final ValueChanged<int>? onChanged;
  const _HourMenu({
    required this.id,
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownMenu<int>(
      key: ValueKey('$id$value'),
      width: 110,
      label: Text(label),
      initialSelection: value,
      enabled: onChanged != null,
      onSelected: (v) => v == null ? null : onChanged?.call(v),
      dropdownMenuEntries: [
        for (var h = 6; h <= 23; h++)
          DropdownMenuEntry(value: h, label: '$h:00'),
      ],
    );
  }
}
