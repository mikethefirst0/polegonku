import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/generated/l10n.dart';

void main() {
  group('habit of the week', () {
    final wed = DateTime(2026, 12, 23); // среда
    test('week starts on Monday', () {
      expect(weekStartOf(wed), DateTime(2026, 12, 21));
      expect(weekStartOf(DateTime(2026, 12, 27)), DateTime(2026, 12, 21));
    });
    test('toggle marks and unmarks a day', () {
      final s = const HabitState(habitId: 'walk').toggle(wed);
      expect(s.doneOn(wed), isTrue);
      expect(s.toggle(wed).doneOn(wed), isFalse);
    });
    test('same week restores marks', () {
      final s = const HabitState(habitId: 'walk').toggle(wed);
      final r = HabitState.fromJson(s.toJson(wed), DateTime(2026, 12, 25));
      expect(r.habitId, 'walk');
      expect(r.doneOn(wed), isTrue);
    });
    test('new week keeps the habit, clears marks, remembers last week', () {
      var s = const HabitState(habitId: 'walk');
      for (var d = 21; d <= 24; d++) {
        s = s.toggle(DateTime(2026, 12, d));
      }
      final r = HabitState.fromJson(s.toJson(wed), DateTime(2026, 12, 29));
      expect(r.habitId, 'walk');
      expect(r.doneDays, isEmpty);
      expect(r.lastWeekDone, 4);
    });
    test('a gap longer than a week does not report stale progress', () {
      final s = const HabitState(habitId: 'walk').toggle(wed);
      final r = HabitState.fromJson(s.toJson(wed), DateTime(2027, 1, 20));
      expect(r.lastWeekDone, 0);
      expect(r.habitId, 'walk');
    });
    test('picking another habit resets marks', () {
      final s = const HabitState(habitId: 'walk').toggle(wed).pick('veg');
      expect(s.habitId, 'veg');
      expect(s.doneDays, isEmpty);
    });
    test('russian plural forms', () {
      String d(int n) => ruPlural(n, 'день', 'дня', 'дней');
      expect(
        [d(0), d(1), d(2), d(4), d(5)],
        ['дней', 'день', 'дня', 'дня', 'дней'],
      );
      expect(
        [d(11), d(12), d(14), d(21), d(22), d(111)],
        ['дней', 'дней', 'дней', 'день', 'дня', 'дней'],
      );
    });
    test('every habit id is unique', () {
      expect({for (final h in habits) h.id}.length, habits.length);
    });
  });

  group('move reminders', () {
    test('hours are inclusive with a step', () {
      expect(moveReminderHours(10, 13, 1), [10, 11, 12, 13]);
      expect(moveReminderHours(10, 19, 3), [10, 13, 16, 19]);
      expect(moveReminderHours(9, 9, 2), [9]);
    });
    test('invalid ranges give no reminders', () {
      expect(moveReminderHours(20, 10, 1), isEmpty);
      expect(moveReminderHours(10, 19, 0), isEmpty);
      expect(moveReminderHours(10, 24, 1), isEmpty);
    });
    test('every hour has a non-empty tip', () {
      final ru = lookupS(const Locale('ru'));
      final en = lookupS(const Locale('en'));
      for (var h = 0; h < 24; h++) {
        expect(moveReminderBody(ru, h), isNotEmpty);
        expect(moveReminderBody(en, h), isNotEmpty);
        expect(moveReminderBody(ru, h), isNot(moveReminderBody(en, h)));
      }
    });
  });
}
