import 'package:flutter/material.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';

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
  const MicroActivitiesPage({super.key});

  @override
  State<MicroActivitiesPage> createState() => _MicroActivitiesPageState();
}

class _MicroActivitiesPageState extends State<MicroActivitiesPage> {
  bool _enabled = false;
  int _start = 10;
  int _end = 19;
  int _every = 1;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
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

  @override
  Widget build(BuildContext context) {
    final count = moveReminderHours(_start, _end, _every).length;
    return Scaffold(
      appBar: AppBar(title: const Text('Движение без усилий')),
      body: ListView(
        padding: const EdgeInsets.all(12),
        children: [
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
