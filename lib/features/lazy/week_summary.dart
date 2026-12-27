import 'package:flutter/material.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Итоги текущей недели: только счётчики действий, без оценок и серий.
class WeekSummary {
  final int weighIns;
  final int photos;
  final int checkIns;
  final int habitDays;
  const WeekSummary({
    this.weighIns = 0,
    this.photos = 0,
    this.checkIns = 0,
    this.habitDays = 0,
  });

  bool get isEmpty => weighIns + photos + checkIns + habitDays == 0;

  /// Считает события с понедельника текущей недели по [now] включительно.
  factory WeekSummary.of({
    required DateTime now,
    required Iterable<DateTime> weighIns,
    required Iterable<DateTime> photos,
    required Iterable<DateTime> checkIns,
    required int habitDays,
  }) {
    final from = weekStartOf(now);
    final to = from.add(const Duration(days: 7));
    int count(Iterable<DateTime> items) =>
        items.where((d) => !d.isBefore(from) && d.isBefore(to)).length;
    // Взвешивания считаем по дням: два замера за утро — это один день.
    final weighDays = {
      for (final d in weighIns)
        if (!d.isBefore(from) && d.isBefore(to)) dayKey(d),
    };
    return WeekSummary(
      weighIns: weighDays.length,
      photos: count(photos),
      checkIns: count(checkIns),
      habitDays: habitDays,
    );
  }
}

class WeekSummaryCard extends StatelessWidget {
  final WeekSummary week;
  const WeekSummaryCard({super.key, required this.week});

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final t = Theme.of(context).textTheme;
    final stats = <(IconData, int, String)>[
      (
        Icons.monitor_weight_outlined,
        week.weighIns,
        s.lazyWeekSummaryWeighIns(week.weighIns),
      ),
      (
        Icons.photo_camera_outlined,
        week.photos,
        s.lazyWeekSummaryPhotos(week.photos),
      ),
      (
        Icons.psychology_alt_outlined,
        week.checkIns,
        s.lazyWeekSummaryCheckIns(week.checkIns),
      ),
      (
        Icons.flag_outlined,
        week.habitDays,
        s.lazyWeekSummaryHabitDays(week.habitDays),
      ),
    ];
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(s.lazyWeekSummaryTitle, style: t.titleMedium),
            const SizedBox(height: 12),
            LayoutBuilder(
              builder: (context, c) {
                final scale = MediaQuery.textScalerOf(context).scale(1);
                final columns = c.maxWidth < 260 || scale > 1.6 ? 1 : 2;
                final width = (c.maxWidth - (columns - 1) * 12) / columns;
                return Wrap(
                  spacing: 12,
                  runSpacing: 10,
                  children: [
                    for (final (icon, value, label) in stats)
                      SizedBox(
                        width: width,
                        child: _Stat(icon: icon, value: value, label: label),
                      ),
                  ],
                );
              },
            ),
            const SizedBox(height: 12),
            Text(
              week.isEmpty
                  ? s.lazyWeekSummaryEmptyHint
                  : s.lazyWeekSummaryDataHint,
              style: t.bodySmall,
            ),
          ],
        ),
      ),
    );
  }
}

class _Stat extends StatelessWidget {
  final IconData icon;
  final int value;
  final String label;
  const _Stat({required this.icon, required this.value, required this.label});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: '$value $label',
      child: ExcludeSemantics(
        child: Row(
          children: [
            Icon(icon, size: 20, color: scheme.primary),
            const SizedBox(width: 8),
            Text('$value', style: t.titleMedium),
            const SizedBox(width: 6),
            Expanded(child: Text(label, style: t.bodySmall)),
          ],
        ),
      ),
    );
  }
}
