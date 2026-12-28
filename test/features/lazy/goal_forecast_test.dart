import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/features/lazy/goal_forecast.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

/// Тренд, который меняется ровно на [perWeek] кг в неделю и заканчивается на [endKg].
List<TrendPoint> _line(double endKg, double perWeek, {int days = 28}) => [
  for (var i = 0; i <= days; i++)
    TrendPoint(
      DateTime(2026, 11, 1).add(Duration(days: i)),
      endKg - perWeek * (days - i) / 7,
      endKg - perWeek * (days - i) / 7,
    ),
];

void main() {
  group('goal forecast', () {
    test('no target or no weigh-ins gives nothing', () {
      expect(goalForecast(_line(90, -0.5), null), isNull);
      expect(goalForecast(_line(90, -0.5), 0), isNull);
      expect(goalForecast(const [], 80), isNull);
    });

    test('steady loss gives weeks and a date', () {
      final f = goalForecast(_line(90, -0.5), 85)!;
      expect(f.reached, isFalse);
      expect(f.remainingKg, closeTo(5, 1e-9));
      expect(f.weeks, 10);
      expect(f.eta, DateTime(2026, 11, 29).add(const Duration(days: 70)));
      expect(f.tooFast, isFalse);
    });

    test('rising or flat trend gives no date', () {
      final up = goalForecast(_line(90, 0.3), 85, startKg: 92)!;
      expect(up.weeks, isNull);
      expect(up.remainingKg, closeTo(5, 1e-9));
      final flat = goalForecast(_line(90, 0), 85)!;
      expect(flat.weeks, isNull);
      expect(flat.reached, isFalse);
    });

    test('goal is reached within tolerance and below it', () {
      expect(goalForecast(_line(85.1, -0.5), 85)!.reached, isTrue);
      final below = goalForecast(_line(84, -0.5), 85)!;
      expect(below.reached, isTrue);
      expect(below.remainingKg, 0);
    });

    test('faster than 1 % of body weight per week is flagged', () {
      expect(goalForecast(_line(90, -1.2), 80)!.tooFast, isTrue);
      expect(goalForecast(_line(90, -0.8), 80)!.tooFast, isFalse);
    });

    test('absurdly distant forecast is hidden', () {
      final f = goalForecast(_line(120, -0.06), 70)!;
      expect(f.weeks, isNull);
      expect(f.eta, isNull);
    });

    test('gaining towards a higher target also works', () {
      final f = goalForecast(_line(60, 0.25), 62)!;
      expect(f.weeks, 8);
      expect(f.tooFast, isFalse);
    });

    test('eta label names the month and adds the year when it differs', () {
      final now = DateTime(2026, 12, 25);
      final ru = lookupS(const Locale('ru'));
      final en = lookupS(const Locale('en'));
      expect(etaLabel(ru, DateTime(2026, 12, 30), now), 'в декабре');
      expect(etaLabel(ru, DateTime(2027, 3, 2), now), 'в марте 2027');
      expect(etaLabel(en, DateTime(2026, 12, 30), now), 'in December');
      expect(etaLabel(en, DateTime(2027, 3, 2), now), 'in March 2027');
    });
  });

  test('next habit follows the list and wraps around', () {
    expect(nextHabit('weigh').id, 'photo');
    expect(nextHabit(habits.last.id).id, habits.first.id);
    expect(nextHabit(null).id, habits.first.id);
  });
}
