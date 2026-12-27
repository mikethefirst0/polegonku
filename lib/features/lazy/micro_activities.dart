import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/features/lazy/steps.dart';
import 'package:opennutritracker/features/lazy/steps_health.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/lazy/weight_health.dart';

/// Микроактивности (NEAT) для сидячей работы и жизни дома.
class MicroActivity {
  final String title;
  final String how;
  final String where;
  const MicroActivity(this.title, this.how, this.where);
}

const microActivities = <MicroActivity>[
  MicroActivity(
    'Встать и пройтись 2 минуты',
    'Каждые 30–45 минут сидения',
    'работа, дом',
  ),
  MicroActivity(
    'Ходить во время звонков',
    'Любой разговор без камеры — на ногах',
    'дом',
  ),
  MicroActivity(
    '10 минут прогулки после еды',
    'Хотя бы по квартире: снижает пик сахара после еды',
    'дом, улица',
  ),
  MicroActivity('20 приседаний', '«Перекус движением» 3–5 раз в день', 'везде'),
  MicroActivity(
    'Лестница 1–2 пролёта',
    'Вместо лифта хотя бы часть пути',
    'подъезд, офис',
  ),
  MicroActivity(
    'Стоя 15 минут в час',
    'Подставка под ноутбук или кухонная столешница',
    'работа',
  ),
  MicroActivity(
    'Упражнения сидя',
    'Подъёмы прямых ног, сжатия ягодиц, разгибания рук с бутылкой воды',
    'за столом, у телевизора',
  ),
  MicroActivity(
    'Аудиокнига только на ходу',
    'Привяжите любимое удовольствие к ходьбе',
    'улица, квартира',
  ),
  MicroActivity(
    'Уборка под музыку',
    '3 песни в бодром темпе ≈ 10 минут',
    'дом',
  ),
  MicroActivity(
    '+1000 шагов к своей норме',
    'Повышайте цель раз в 2 недели, не раньше',
    'везде',
  ),
];

/// Часы, в которые приходит напоминание: от [start] до [end] включительно
/// с шагом [every] часов. Пустой список, если интервал задан неверно.
List<int> moveReminderHours(int start, int end, int every) {
  if (every < 1 || start < 0 || end > 23 || start > end) return const [];
  return [for (var h = start; h <= end; h += every) h];
}

/// Текст напоминания: каждый час — другая микроактивность.
String moveReminderBody(int hour) {
  final a = microActivities[hour % microActivities.length];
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
    final on = enabled ?? _enabled;
    var s = start ?? _start;
    var e = end ?? _end;
    if (s > e) {
      if (start != null) {
        e = s;
      } else {
        s = e;
      }
    }
    final ev = every ?? _every;
    setState(() => _busy = true);
    var applied = on;
    try {
      final service = locator<NotificationService>();
      if (on) {
        final granted = await service.requestPermission();
        if (granted) {
          await service.scheduleMoveReminders(
            hours: moveReminderHours(s, e, ev),
            title: 'Пора размяться',
            bodyFor: moveReminderBody,
            channelName: 'Напоминания размяться',
            channelDescription:
                'Короткие напоминания встать и подвигаться в течение дня',
          );
        } else {
          applied = false;
          _toast('Уведомления запрещены. Разрешите их в настройках телефона.');
        }
      } else {
        await service.cancelMoveReminders();
      }
    } catch (_) {
      applied = false;
      _toast('Не удалось настроить напоминания.');
    }
    await LazyStore.update(
      (d) => d['move'] = {'on': applied, 'start': s, 'end': e, 'every': ev},
    );
    if (!mounted) return;
    setState(() {
      _enabled = applied;
      _start = s;
      _end = e;
      _every = ev;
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
    _toast(saved ? 'Вес записан.' : 'Не удалось записать вес.');
  }

  Widget _weightCard(BuildContext context) {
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
                    'Вес',
                    style: theme.textTheme.titleMedium,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._weightContent(theme),
          ],
        ),
      ),
    );
  }

  List<Widget> _weightContent(ThemeData theme) {
    if (_weightLoading) {
      return const [
        Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Читаем вес…')),
          ],
        ),
      ];
    }
    if (_weightDenied) {
      return [
        const Text('Доступ к весу не выдан. Можно разрешить его позже.'),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-allow',
          child: OutlinedButton(
            onPressed: _loadWeight,
            child: const Text('Разрешить'),
          ),
        ),
      ];
    }
    if (_weightUnavailable) {
      return [
        const Text(
          'Вес сейчас недоступен: Health Connect не найден или не поддерживается.',
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-retry',
          child: OutlinedButton(
            onPressed: _loadWeight,
            child: const Text('Повторить'),
          ),
        ),
      ];
    }
    if (_weightFailed) {
      return [
        const Text('Не удалось прочитать вес. Попробуйте ещё раз позже.'),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-retry',
          child: OutlinedButton(
            onPressed: _loadWeight,
            child: const Text('Повторить'),
          ),
        ),
      ];
    }
    if (!_weightLoaded) {
      return [
        Text(
          'Покажем последний вес из Health Connect. Доступ спросим только по кнопке.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-weight-show',
          child: FilledButton.tonal(
            onPressed: _loadWeight,
            child: const Text('Показать вес'),
          ),
        ),
      ];
    }

    final latest = _latestWeight;
    if (latest == null) {
      return [
        const Text('Пока нет данных о весе.'),
        const SizedBox(height: 4),
        Text(
          'Так бывает, если умные весы ещё не передают вес в Health Connect.',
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
            label: const Text('Обновить'),
          ),
        ),
      ];
    }

    final kg = '${latest.kilograms.toStringAsFixed(1).replaceAll('.', ',')} кг';
    final day = latest.time.day.toString().padLeft(2, '0');
    final month = latest.time.month.toString().padLeft(2, '0');
    final date = '$day.$month.${latest.time.year}';
    return [
      Text(kg, style: theme.textTheme.headlineSmall),
      const SizedBox(height: 2),
      Text(
        'Последнее взвешивание: $date',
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
            const Expanded(child: Text('Вес записан в дневник.')),
          ],
        )
      else
        Semantics(
          identifier: 'movement-weight-save',
          child: FilledButton.tonal(
            onPressed: _weightSaving ? null : _storeLatestWeight,
            child: Text(_weightSaving ? 'Записываем…' : 'Записать вес'),
          ),
        ),
      const SizedBox(height: 4),
      Semantics(
        identifier: 'movement-weight-refresh',
        child: TextButton.icon(
          onPressed: _loadWeight,
          icon: const Icon(Icons.refresh),
          label: const Text('Обновить'),
        ),
      ),
    ];
  }

  Widget _stepsCard(BuildContext context) {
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
                  child: Text('Шаги', style: theme.textTheme.titleMedium),
                ),
              ],
            ),
            const SizedBox(height: 8),
            ..._stepsContent(theme),
          ],
        ),
      ),
    );
  }

  List<Widget> _stepsContent(ThemeData theme) {
    if (_stepsLoading) {
      return const [
        Row(
          children: [
            SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            ),
            SizedBox(width: 12),
            Expanded(child: Text('Читаем шаги…')),
          ],
        ),
      ];
    }
    if (_stepsDenied) {
      return [
        const Text('Доступ к шагам не выдан. Можно разрешить его позже.'),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-allow',
          child: OutlinedButton(
            onPressed: _loadSteps,
            child: const Text('Разрешить'),
          ),
        ),
      ];
    }
    if (_stepsUnavailable) {
      return [
        const Text(
          'Шаги сейчас недоступны: Health Connect не найден или не поддерживается.',
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-retry',
          child: OutlinedButton(
            onPressed: _loadSteps,
            child: const Text('Повторить'),
          ),
        ),
      ];
    }
    if (_stepsFailed) {
      return [
        const Text('Не удалось прочитать шаги. Попробуйте ещё раз позже.'),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-retry',
          child: OutlinedButton(
            onPressed: _loadSteps,
            child: const Text('Повторить'),
          ),
        ),
      ];
    }
    if (!_stepsLoaded) {
      return [
        Text(
          'Покажем шаги из Health Connect. Доступ спросим только по кнопке.',
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 8),
        Semantics(
          identifier: 'movement-steps-show',
          child: FilledButton.tonal(
            onPressed: _loadSteps,
            child: const Text('Показать шаги'),
          ),
        ),
      ];
    }

    final now = _now();
    final today = stepsOnDay(_stepDays, now);
    final week = stepsThisWeek(_stepDays, now: now);
    if (today == 0 && week == 0) {
      return [
        const Text('Пока нет данных о шагах.'),
        const SizedBox(height: 4),
        Text(
          'Так бывает, если Health Connect пока не получает шаги с телефона, '
          'часов или приложения-шагомера.',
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
            label: const Text('Обновить'),
          ),
        ),
      ];
    }
    return [
      Wrap(
        spacing: 24,
        runSpacing: 12,
        children: [
          _StepCount(label: 'Сегодня', value: today),
          _StepCount(label: 'За неделю', value: week),
        ],
      ),
      const SizedBox(height: 4),
      Semantics(
        identifier: 'movement-steps-refresh',
        child: TextButton.icon(
          onPressed: _loadSteps,
          icon: const Icon(Icons.refresh),
          label: const Text('Обновить'),
        ),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final count = moveReminderHours(_start, _end, _every).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Движение без усилий')),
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
                  title: const Text('Напоминать размяться'),
                  subtitle: Text(
                    _enabled
                        ? '$count в день, с $_start:00 до $_end:00'
                        : 'Тихое уведомление с идеей на 1–2 минуты',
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
                          label: 'С',
                          value: _start,
                          onChanged: _busy ? null : (v) => _apply(start: v),
                        ),
                        _HourMenu(
                          label: 'До',
                          value: _end,
                          onChanged: _busy ? null : (v) => _apply(end: v),
                        ),
                        DropdownMenu<int>(
                          width: 150,
                          label: const Text('Как часто'),
                          initialSelection: _every,
                          enabled: !_busy,
                          onSelected: (v) =>
                              v == null ? null : _apply(every: v),
                          dropdownMenuEntries: const [
                            DropdownMenuEntry(value: 1, label: 'каждый час'),
                            DropdownMenuEntry(value: 2, label: 'раз в 2 часа'),
                            DropdownMenuEntry(value: 3, label: 'раз в 3 часа'),
                          ],
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          const Padding(
            padding: EdgeInsets.fromLTRB(4, 12, 4, 4),
            child: Text(
              'Бытовая активность (NEAT) у разных людей отличается на сотни ккал в день. '
              'Для сидячего образа жизни это главный рычаг: выберите одну привычку на неделю.',
            ),
          ),
          for (final a in microActivities)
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
    final theme = Theme.of(context);
    final count = '$value ${ruPlural(value, 'шаг', 'шага', 'шагов')}';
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
  final String label;
  final int value;
  final ValueChanged<int>? onChanged;
  const _HourMenu({
    required this.label,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return DropdownMenu<int>(
      key: ValueKey('$label$value'),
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
