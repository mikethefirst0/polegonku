import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/lazy_store.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';

void main() {
  test('CheckIn.tryParse accepts a valid entry', () {
    final c = CheckIn.tryParse({
      'at': '2026-12-20T13:00:00.000',
      'h': 4,
      'r': 'Голод',
    });
    expect(c, isNotNull);
    expect(c!.at, DateTime(2026, 12, 20, 13));
    expect(c.hunger, 4);
    expect(c.reason, 'Голод');
  });

  test('CheckIn.tryParse skips broken entries', () {
    final valid = {'at': '2026-12-20T13:00:00.000', 'h': 4, 'r': 'Голод'};
    expect(CheckIn.tryParse(null), isNull);
    expect(CheckIn.tryParse('not a map'), isNull);
    expect(CheckIn.tryParse({...valid, 'h': 0}), isNull);
    expect(CheckIn.tryParse({...valid, 'h': 11}), isNull);
    expect(CheckIn.tryParse({...valid, 'h': '5'}), isNull);
    expect(CheckIn.tryParse({...valid, 'at': 'не дата'}), isNull);
    expect(CheckIn.tryParse({...valid}..remove('r')), isNull);
  });

  test('HabitState.fromJson tolerates non-map values', () {
    final now = DateTime(2026, 12, 23);
    for (final value in [5, 'строка', <Object?>[], null]) {
      final s = HabitState.fromJson(value, now);
      expect(s.habitId, isNull);
      expect(s.doneDays, isEmpty);
      expect(s.lastWeekDone, 0);
    }
  });

  test('HabitState.fromJson skips broken fields', () {
    final s = HabitState.fromJson({
      'id': 7,
      'done': [1, '2026-12-21'],
      'week': '2026-12-21',
      'last': 'x',
    }, DateTime(2026, 12, 23));
    expect(s.habitId, isNull);
    expect(s.doneDays, {'2026-12-21'});
    expect(s.lastWeekDone, 0);
  });

  test('storedInt keeps inclusive bounds and rejects other types', () {
    expect(storedInt(0, min: 0, max: 23), 0);
    expect(storedInt(23, min: 0, max: 23), 23);
    expect(storedInt(-1, min: 0, max: 23), isNull);
    expect(storedInt(24, min: 0, max: 23), isNull);
    expect(storedInt(4.0, min: 0, max: 23), isNull);
    expect(storedInt('4', min: 0, max: 23), isNull);
    expect(storedInt(null, min: 0, max: 23), isNull);
  });
}
