import 'package:flutter/material.dart';
import 'package:opennutritracker/features/lazy/habit_reminder.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// «Привычка недели»: одна маленькая привычка за раз, без серий и наказаний.
class Habit {
  final String id;
  const Habit(this.id);
}

const habits = <Habit>[
  Habit('weigh'),
  Habit('photo'),
  Habit('protein'),
  Habit('veg'),
  Habit('drinks'),
  Habit('walk'),
  Habit('standup'),
  Habit('hunger'),
  Habit('sleep'),
  Habit('slow'),
];

String habitTitle(S s, String id) => switch (id) {
  'weigh' => s.lazyHabitWeighTitle,
  'photo' => s.lazyHabitPhotoTitle,
  'protein' => s.lazyHabitProteinTitle,
  'veg' => s.lazyHabitVegTitle,
  'drinks' => s.lazyHabitDrinksTitle,
  'walk' => s.lazyHabitWalkTitle,
  'standup' => s.lazyHabitStandupTitle,
  'hunger' => s.lazyHabitHungerTitle,
  'sleep' => s.lazyHabitSleepTitle,
  'slow' => s.lazyHabitSlowTitle,
  _ => id,
};

String habitWhy(S s, String id) => switch (id) {
  'weigh' => s.lazyHabitWeighWhy,
  'photo' => s.lazyHabitPhotoWhy,
  'protein' => s.lazyHabitProteinWhy,
  'veg' => s.lazyHabitVegWhy,
  'drinks' => s.lazyHabitDrinksWhy,
  'walk' => s.lazyHabitWalkWhy,
  'standup' => s.lazyHabitStandupWhy,
  'hunger' => s.lazyHabitHungerWhy,
  'sleep' => s.lazyHabitSleepWhy,
  'slow' => s.lazyHabitSlowWhy,
  _ => '',
};

Habit? habitById(String? id) {
  for (final h in habits) {
    if (h.id == id) return h;
  }
  return null;
}

/// Следующая по списку привычка: список идёт от простого к сложному,
/// после последней снова первая.
Habit nextHabit(String? id) {
  final i = habits.indexWhere((h) => h.id == id);
  return habits[(i + 1) % habits.length];
}

/// Русская форма множественного числа: 1 день, 2 дня, 5 дней.
String ruPlural(int n, String one, String few, String many) {
  final mod100 = n.abs() % 100;
  final mod10 = mod100 % 10;
  if (mod100 >= 11 && mod100 <= 14) return many;
  if (mod10 == 1) return one;
  if (mod10 >= 2 && mod10 <= 4) return few;
  return many;
}

DateTime weekStartOf(DateTime d) {
  final day = DateTime(d.year, d.month, d.day);
  return day.subtract(Duration(days: day.weekday - 1));
}

String dayKey(DateTime d) =>
    '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

class HabitState {
  final String? habitId;
  final Set<String> doneDays;

  /// Сколько дней привычка была отмечена на прошлой неделе (для мягкой подсказки).
  final int lastWeekDone;
  const HabitState({
    this.habitId,
    this.doneDays = const {},
    this.lastWeekDone = 0,
  });

  /// Читает сохранённое состояние; при смене недели отметки обнуляются,
  /// а привычка остаётся — пропуск не «сгорает» и ничего не отнимает.
  factory HabitState.fromJson(Object? j, DateTime now) {
    if (j is! Map) return const HabitState();
    final rawDone = j['done'];
    final done = {
      if (rawDone is List)
        for (final d in rawDone)
          if (d is String) d,
    };
    final rawId = j['id'];
    final habitId = rawId is String ? rawId : null;
    final week = dayKey(weekStartOf(now));
    if (j['week'] == week) {
      return HabitState(
        habitId: habitId,
        doneDays: done,
        lastWeekDone: storedInt(j['last'], min: 0, max: 7) ?? 0,
      );
    }
    final previous = dayKey(
      weekStartOf(weekStartOf(now).subtract(const Duration(days: 1))),
    );
    return HabitState(
      habitId: habitId,
      lastWeekDone: j['week'] == previous ? done.length : 0,
    );
  }

  Map<String, dynamic> toJson(DateTime now) => {
    'id': habitId,
    'week': dayKey(weekStartOf(now)),
    'done': doneDays.toList()..sort(),
    'last': lastWeekDone,
  };

  bool doneOn(DateTime d) => doneDays.contains(dayKey(d));

  HabitState toggle(DateTime d) {
    final k = dayKey(d);
    final next = {...doneDays};
    if (!next.remove(k)) next.add(k);
    return HabitState(
      habitId: habitId,
      doneDays: next,
      lastWeekDone: lastWeekDone,
    );
  }

  HabitState pick(String id) =>
      id == habitId ? this : HabitState(habitId: id, lastWeekDone: 0);
}

class HabitCard extends StatelessWidget {
  final HabitState state;
  final DateTime now;
  final VoidCallback onToggleToday;
  final ValueChanged<String> onPick;
  final HabitReminder reminder;
  final bool reminderBusy;
  final ValueChanged<bool>? onToggleReminder;
  final VoidCallback? onPickReminderTime;
  const HabitCard({
    super.key,
    required this.state,
    required this.now,
    required this.onToggleToday,
    required this.onPick,
    this.reminder = const HabitReminder(),
    this.reminderBusy = false,
    this.onToggleReminder,
    this.onPickReminderTime,
  });

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    final habit = habitById(state.habitId);
    if (habit == null) {
      return Card(
        child: ListTile(
          leading: const Icon(Icons.flag_outlined),
          title: Text(s.lazyHabitEmptyTitle),
          subtitle: Text(s.lazyHabitEmptySubtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () => _pick(context),
        ),
      );
    }
    final start = weekStartOf(now);
    final doneToday = state.doneOn(now);
    final letters = [
      s.lazyHabitDayMon,
      s.lazyHabitDayTue,
      s.lazyHabitDayWed,
      s.lazyHabitDayThu,
      s.lazyHabitDayFri,
      s.lazyHabitDaySat,
      s.lazyHabitDaySun,
    ];
    return Card(
      clipBehavior: Clip.antiAlias,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 8, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        s.lazyHabitCardTitle,
                        style: t.labelLarge?.copyWith(color: scheme.primary),
                      ),
                    ),
                    TextButton(
                      onPressed: () => _pick(context),
                      child: Text(s.lazyHabitChangeButton),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(habitTitle(s, habit.id), style: t.titleMedium),
                      const SizedBox(height: 2),
                      Text(habitWhy(s, habit.id), style: t.bodySmall),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          for (var i = 0; i < 7; i++)
                            Expanded(
                              child: _DayDot(
                                label: letters[i],
                                done: state.doneOn(
                                  start.add(Duration(days: i)),
                                ),
                                today: i == now.weekday - 1,
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 12),
                      SizedBox(
                        width: double.infinity,
                        child: doneToday
                            ? FilledButton.tonalIcon(
                                onPressed: onToggleToday,
                                icon: const Icon(Icons.check_circle),
                                label: Text(s.lazyHabitDoneToday),
                              )
                            : OutlinedButton.icon(
                                onPressed: onToggleToday,
                                icon: const Icon(Icons.check),
                                label: Text(s.lazyHabitMarkToday),
                              ),
                      ),
                      if (state.lastWeekDone >= 4 &&
                          state.doneDays.isEmpty) ...[
                        const SizedBox(height: 8),
                        Text(
                          s.lazyHabitLastWeek(state.lastWeekDone),
                          style: t.bodySmall,
                        ),
                        Align(
                          alignment: AlignmentDirectional.centerStart,
                          child: TextButton.icon(
                            onPressed: () => onPick(nextHabit(habit.id).id),
                            icon: const Icon(Icons.arrow_forward),
                            label: Text(
                              s.lazyHabitNextButton(
                                habitTitle(
                                  s,
                                  nextHabit(habit.id).id,
                                ).toLowerCase(),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
              ],
            ),
          ),
          // The reminder rows sit outside the body padding so the divider
          // spans the card and the tiles keep Material's 16dp inset, lining up
          // with the habit text above.
          if (onToggleReminder != null) ...[
            const Divider(height: 1),
            Semantics(
              identifier: 'lazy-habit-reminder-switch',
              child: SwitchListTile(
                secondary: const Icon(Icons.alarm),
                title: Text(s.lazyHabitReminderTitle),
                subtitle: Text(
                  reminder.enabled
                      ? s.lazyMeasurementsReminderDaily(reminder.timeLabel)
                      : s.lazyHabitReminderQuiet,
                ),
                value: reminder.enabled,
                onChanged: reminderBusy ? null : onToggleReminder,
              ),
            ),
            if (reminder.enabled)
              Semantics(
                identifier: 'lazy-habit-reminder-time',
                child: ListTile(
                  leading: const Icon(Icons.schedule),
                  title: Text(s.lazyMeasurementsTimeLabel),
                  trailing: Text(reminder.timeLabel, style: t.titleMedium),
                  onTap: reminderBusy ? null : onPickReminderTime,
                ),
              ),
          ],
        ],
      ),
    );
  }

  void _pick(BuildContext context) =>
      showHabitPicker(context, current: state.habitId, onPick: onPick);
}

/// Нижний лист с выбором привычки недели.
void showHabitPicker(
  BuildContext context, {
  required String? current,
  required ValueChanged<String> onPick,
}) {
  showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (c) {
      final s = S.of(c);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.7,
        maxChildSize: 0.9,
        builder: (_, controller) => ListView(
          controller: controller,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: Text(
                s.lazyHabitPickerTitle,
                style: Theme.of(c).textTheme.titleLarge,
              ),
            ),
            for (final h in habits)
              ListTile(
                leading: Icon(
                  h.id == current
                      ? Icons.radio_button_checked
                      : Icons.radio_button_off,
                ),
                title: Text(habitTitle(s, h.id)),
                subtitle: Text(habitWhy(s, h.id)),
                onTap: () {
                  Navigator.pop(c);
                  onPick(h.id);
                },
              ),
          ],
        ),
      );
    },
  );
}

class _DayDot extends StatelessWidget {
  final String label;
  final bool done;
  final bool today;
  const _DayDot({required this.label, required this.done, required this.today});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$label: ${done ? s.lazyHabitDayDone : s.lazyHabitDayNotDone}',
      child: Column(
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: done ? scheme.primary : Colors.transparent,
              border: Border.all(
                color: done || today ? scheme.primary : scheme.outlineVariant,
                width: today ? 2 : 1,
              ),
            ),
            child: done
                ? Icon(Icons.check, size: 14, color: scheme.onPrimary)
                : null,
          ),
          const SizedBox(height: 4),
          ExcludeSemantics(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                label,
                maxLines: 1,
                style: Theme.of(context).textTheme.labelSmall,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
