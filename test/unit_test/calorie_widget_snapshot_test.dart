import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/widget/calorie_widget_snapshot.dart';

void main() {
  group('CalorieWidgetSnapshot.fromHome', () {
    test('maps supplied intake and goal to rounded kilocalories', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 180.4,
        goalKcal: 2000.6,
        offsetMinutes: 0,
        now: DateTime(2026, 9, 23, 13, 0),
      );

      expect(snapshot.hasData, isTrue);
      expect(snapshot.consumedKcal, 180);
      expect(snapshot.goalKcal, 2001);
      expect(snapshot.dayId, '2026-09-23');
      expect(snapshot.toJson(), {
        'hasData': true,
        'day': '2026-09-23',
        'offsetMinutes': 0,
        'consumed': 180,
        'goal': 2001,
      });
    });

    test('no macro figures are stored as an absent key, not a null', () async {
      // Older readers decode the same snapshot unchanged.
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 10,
        goalKcal: 2000,
        offsetMinutes: 0,
        now: DateTime(2026, 9, 23, 13, 0),
      );

      expect(snapshot.toJson().containsKey('macros'), isFalse);
      expect(CalorieWidgetMacros.fromJson(snapshot.toJson()['macros']), isNull);
    });

    test('macro figures round-trip grams and goals', () async {
      const macros = CalorieWidgetMacros(
        proteinIntakeG: 9,
        proteinGoalG: 75,
        carbsIntakeG: 20,
        carbsGoalG: 300,
        fatsIntakeG: 4,
        fatsGoalG: 67,
      );
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 10,
        goalKcal: 2000,
        offsetMinutes: 0,
        now: DateTime(2026, 9, 23, 13, 0),
        macros: macros,
      );

      expect(snapshot.macros, macros);
      expect(CalorieWidgetMacros.fromJson(snapshot.toJson()['macros']), macros);
    });

    test('a snapshot without a goal carries no macro rows', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 40,
        goalKcal: 0,
        offsetMinutes: 0,
        now: DateTime(2026, 9, 23, 8, 0),
        macros: const CalorieWidgetMacros(
          proteinIntakeG: 9,
          proteinGoalG: 75,
          carbsIntakeG: 20,
          carbsGoalG: 300,
          fatsIntakeG: 4,
          fatsGoalG: 67,
        ),
      );

      expect(snapshot.macros, isNull);
    });

    test('water is stored as its own keys when a water goal exists', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 180,
        goalKcal: 2000,
        offsetMinutes: 0,
        waterMl: 750,
        waterGoalMl: 2000,
        now: DateTime(2026, 9, 23, 13, 0),
      );

      expect(snapshot.waterMl, 750);
      expect(snapshot.waterGoalMl, 2000);
      expect(snapshot.toJson(), {
        'hasData': true,
        'day': '2026-09-23',
        'offsetMinutes': 0,
        'consumed': 180,
        'goal': 2000,
        'water': 750,
        'waterGoal': 2000,
      });
    });

    test(
      'no water goal leaves the water keys out, so readers hide the row',
      () {
        final snapshot = CalorieWidgetSnapshot.fromHome(
          consumedKcal: 180,
          goalKcal: 2000,
          offsetMinutes: 0,
          waterMl: 750,
          now: DateTime(2026, 9, 23, 13, 0),
        );

        expect(snapshot.waterMl, 0);
        expect(snapshot.waterGoalMl, 0);
        expect(snapshot.toJson().containsKey('water'), isFalse);
        expect(snapshot.toJson().containsKey('waterGoal'), isFalse);
      },
    );

    test('negative water figures never reach the widget', () {
      final negativeIntake = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 180,
        goalKcal: 2000,
        offsetMinutes: 0,
        waterMl: -30,
        waterGoalMl: 2000,
        now: DateTime(2026, 9, 23, 13, 0),
      );
      final negativeGoal = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 180,
        goalKcal: 2000,
        offsetMinutes: 0,
        waterMl: 750,
        waterGoalMl: -2000,
        now: DateTime(2026, 9, 23, 13, 0),
      );

      expect(negativeIntake.waterMl, 0);
      expect(negativeIntake.toJson()['water'], 0);
      expect(negativeIntake.toJson()['waterGoal'], 2000);
      expect(negativeGoal.waterMl, 0);
      expect(negativeGoal.waterGoalMl, 0);
      expect(negativeGoal.toJson().containsKey('waterGoal'), isFalse);
    });

    test('a placeholder snapshot carries no water', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 40,
        goalKcal: 0,
        offsetMinutes: 0,
        waterMl: 500,
        waterGoalMl: 2000,
        now: DateTime(2026, 9, 23, 8, 0),
      );

      expect(snapshot.waterMl, 0);
      expect(snapshot.waterGoalMl, 0);
      expect(snapshot.toJson().containsKey('water'), isFalse);
    });

    test('a zero goal is a placeholder, not a progress ring', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 40,
        goalKcal: 0,
        offsetMinutes: 0,
        now: DateTime(2026, 9, 23, 8, 0),
      );

      expect(snapshot.hasData, isFalse);
      expect(snapshot.toJson()['hasData'], isFalse);
      expect(snapshot.toJson()['consumed'], 0);
    });

    test('an out-of-range offset is treated as midnight', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 10,
        goalKcal: 2000,
        offsetMinutes: 24 * 60,
        now: DateTime(2026, 9, 23, 1, 0),
      );

      expect(snapshot.offsetMinutes, 0);
      expect(snapshot.dayId, '2026-09-23');
    });
  });

  group('CalorieWidgetSnapshot logical day', () {
    test('a 04:00 boundary files 01:00 under the previous day', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 100,
        goalKcal: 2000,
        offsetMinutes: 4 * 60,
        now: DateTime(2026, 9, 23, 1, 0),
      );

      expect(snapshot.dayId, '2026-09-22');
      expect(snapshot.isCurrentAt(DateTime(2026, 9, 23, 2, 0)), isTrue);
      expect(snapshot.isCurrentAt(DateTime(2026, 9, 23, 5, 0)), isFalse);
    });

    test('the next boundary is the following day at the offset', () {
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 100,
        goalKcal: 2000,
        offsetMinutes: 4 * 60,
        now: DateTime(2026, 9, 23, 1, 0),
      );

      expect(snapshot.nextBoundary(), DateTime(2026, 9, 23, 4, 0));
    });

    test('isCurrentAt follows DayBoundaryCalc for the stored offset', () {
      final now = DateTime(2026, 9, 23, 18, 30);
      final snapshot = CalorieWidgetSnapshot.fromHome(
        consumedKcal: 500,
        goalKcal: 2200,
        offsetMinutes: 0,
        now: now,
      );
      final logical = DayBoundaryCalc.logicalDayOfMinutes(now, 0);

      expect(snapshot.dayId, CalorieWidgetSnapshot.formatDayId(logical));
      expect(snapshot.isCurrentAt(now), isTrue);
      expect(snapshot.isCurrentAt(DateTime(2026, 9, 24, 0, 5)), isFalse);
    });
  });
}
