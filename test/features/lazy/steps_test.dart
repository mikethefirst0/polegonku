import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/steps.dart';

void main() {
  final monday = DateTime(2026, 12, 21);
  final tuesday = DateTime(2026, 12, 22);

  test('parses daily step pairs from the channel', () {
    final parsed = parseDailySteps([
      [monday.millisecondsSinceEpoch, 1234],
      [tuesday.millisecondsSinceEpoch, 5678],
    ]);
    expect(parsed, [(day: monday, steps: 1234), (day: tuesday, steps: 5678)]);
  });

  test('empty response gives no days', () {
    expect(parseDailySteps([]), isEmpty);
  });

  test('junk instead of a list is ignored', () {
    expect(parseDailySteps('oops'), isEmpty);
    expect(parseDailySteps(null), isEmpty);
    expect(parseDailySteps({'steps': 100}), isEmpty);
  });

  test('malformed pairs and non-numbers are skipped', () {
    final parsed = parseDailySteps([
      [monday.millisecondsSinceEpoch],
      'not a pair',
      [monday.millisecondsSinceEpoch, 'many'],
      ['yesterday', 100],
      [tuesday.millisecondsSinceEpoch, 2500],
    ]);
    expect(parsed, [(day: tuesday, steps: 2500)]);
  });

  test('negative step counts are skipped', () {
    final parsed = parseDailySteps([
      [monday.millisecondsSinceEpoch, -10],
      [tuesday.millisecondsSinceEpoch, 3000],
    ]);
    expect(parsed, [(day: tuesday, steps: 3000)]);
  });

  test('day total counts only that calendar day and sums duplicates', () {
    final sunday = DateTime(2026, 12, 27, 23, 59);
    final days = [
      (day: monday, steps: 1000),
      (day: DateTime(2026, 12, 27), steps: 234),
      (day: DateTime(2026, 12, 27), steps: 6),
      (day: DateTime(2026, 12, 28), steps: 5000),
    ];

    expect(stepsOnDay(days, sunday), 240);
    expect(stepsOnDay(days, tuesday), 0);
  });

  test('week total starts on Monday', () {
    final sunday = DateTime(2026, 12, 27);
    final days = [
      (day: DateTime(2026, 12, 20), steps: 9000), // previous Sunday
      (day: DateTime(2026, 12, 21), steps: 1000), // Monday
      (day: DateTime(2026, 12, 27), steps: 234), // Sunday
      (day: DateTime(2026, 12, 28), steps: 5000), // next Monday
    ];
    expect(stepsThisWeek(days, now: sunday), 1234);
  });
}
