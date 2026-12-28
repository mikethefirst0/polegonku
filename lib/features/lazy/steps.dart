import 'package:opennutritracker/features/lazy/weekly_habit.dart';

/// Разбирает ответ канала `readDailySteps` в дни и число шагов.
///
/// Ожидается список пар `[начало суток в миллисекундах, шаги]`, но мусор не
/// должен ронять вкладку: не-список, короткие пары, не-числа и отрицательные
/// значения пропускаются. Время суток отбрасывается, чтобы день сравнивался
/// как календарная дата в локальном часовом поясе.
List<({DateTime day, int steps})> parseDailySteps(Object? raw) {
  if (raw is! List) return [];

  final days = <({DateTime day, int steps})>[];
  for (final item in raw) {
    if (item is! List || item.length < 2) continue;
    final rawMillis = item[0];
    final rawSteps = item[1];
    if (rawMillis is! int || rawSteps is! int || rawSteps < 0) continue;

    final DateTime moment;
    try {
      moment = DateTime.fromMillisecondsSinceEpoch(rawMillis);
    } catch (_) {
      continue;
    }
    days.add((
      day: DateTime(moment.year, moment.month, moment.day),
      steps: rawSteps,
    ));
  }
  return days;
}

/// Шаги за один календарный день; несколько записей за день складываются.
int stepsOnDay(Iterable<({DateTime day, int steps})> days, DateTime date) {
  final target = DateTime(date.year, date.month, date.day);
  var total = 0;
  for (final entry in days) {
    if (entry.steps < 0) continue;
    final day = DateTime(entry.day.year, entry.day.month, entry.day.day);
    if (day == target) total += entry.steps;
  }
  return total;
}

/// Сумма шагов за календарную неделю с понедельника, как в [weekStartOf].
///
/// Считает только дни текущей недели; будущие и прошлые даты не входят.
/// Отрицательные значения на всякий случай игнорируются.
int stepsThisWeek(
  Iterable<({DateTime day, int steps})> days, {
  required DateTime now,
}) {
  final start = weekStartOf(now);
  final end = DateTime(start.year, start.month, start.day + 7);
  var total = 0;
  for (final entry in days) {
    if (entry.steps < 0) continue;
    final day = DateTime(entry.day.year, entry.day.month, entry.day.day);
    if (!day.isBefore(start) && day.isBefore(end)) total += entry.steps;
  }
  return total;
}
