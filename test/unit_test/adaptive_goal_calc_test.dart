import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/adaptive_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/utils/calc/adaptive_goal_calc.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';

final _today = DateTime(2026, 11, 10);

DateTime _daysAgo(int days) =>
    DateTime(_today.year, _today.month, _today.day - days);

UserEntity _user({
  int age = 35,
  double weightKg = 90,
  double heightCm = 180,
  UserGenderEntity gender = UserGenderEntity.male,
  double? weeklyGoalKg = -0.5,
}) => UserEntity(
  birthday: DateTime.now().subtract(Duration(days: age * 366)),
  heightCM: heightCm,
  weightKG: weightKg,
  gender: gender,
  goal: UserWeightGoalEntity.loseWeight,
  pal: UserPALEntity.sedentary,
  weeklyWeightGoalKg: weeklyGoalKg,
);

List<DayValue> _daily(double value, {int from = 1, int to = 28}) => [
  for (var i = from; i <= to; i++) (day: _daysAgo(i), value: value),
];

/// Weigh-ins on a straight line that ends at [endKg] today.
List<DayValue> _weights({
  double endKg = 90,
  double kgPerWeek = 0,
  int days = 28,
  int step = 1,
}) => [
  for (var i = 0; i <= days; i += step)
    (day: _daysAgo(i), value: endKg - kgPerWeek * i / 7),
];

AdaptiveGoalReview _review({
  UserEntity? user,
  List<DayValue>? intake,
  List<DayValue>? weights,
  List<DayValue> activity = const [],
  double adjustment = 0,
  DateTime? lastAppliedDay,
}) {
  final u = user ?? _user();
  return AdaptiveGoalCalc.review(
    user: u,
    today: _today,
    intake: intake ?? _daily(CalorieGoalCalc.getTdee(u)),
    weights: weights ?? _weights(endKg: u.weightKG),
    activity: activity,
    currentAdjustmentKcal: adjustment,
    lastAppliedDay: lastAppliedDay,
  );
}

Matcher _blocked(AdaptiveGoalBlock reason) =>
    equals(AdaptiveGoalBlocked(reason));

void main() {
  final tdee = CalorieGoalCalc.getTdee(_user());

  group('expenditure', () {
    test('losing weight means burning more than was eaten', () {
      final review =
          _review(
                intake: _daily(tdee - 400),
                weights: _weights(kgPerWeek: -0.5),
              )
              as AdaptiveGoalProposal;

      // 0.5 kg a week is 550 kcal a day.
      expect(review.estimate.weeklyWeightChangeKg, closeTo(-0.5, 1e-6));
      expect(review.estimate.observedKcal, closeTo(tdee + 150, 1e-6));
      expect(review.changeKcal, 150);
    });

    test('a stalled weight on a deficit lowers the goal', () {
      final review =
          _review(intake: _daily(tdee - 120)) as AdaptiveGoalProposal;

      expect(review.changeKcal, -120);
      expect(review.isPartial, isFalse);
      expect(
        review.proposedGoalKcal - review.currentGoalKcal,
        closeTo(-120, 1e-6),
      );
    });

    test('logged activity is not counted twice', () {
      // The goal adds today's workouts itself, so 300 kcal a day of them
      // explains the higher expenditure and the base stays as it is.
      final review = _review(intake: _daily(tdee + 300), activity: _daily(300));

      expect(review, isA<AdaptiveGoalOnTrack>());
    });

    test('the current adjustment is replaced, not added to', () {
      final review = _review(intake: _daily(tdee + 100), adjustment: 100);

      expect(review, isA<AdaptiveGoalOnTrack>());
    });

    test('partly logged days, today and older days do not count', () {
      final review =
          _review(
                intake: [
                  ..._daily(tdee, from: 1, to: 20),
                  ..._daily(tdee * 0.3, from: 21, to: 28),
                  (day: _today, value: tdee * 3),
                  (day: _daysAgo(29), value: tdee * 3),
                ],
              )
              as AdaptiveGoalOnTrack;

      expect(review.estimate.loggedDays, 20);
      expect(review.estimate.averageIntakeKcal, closeTo(tdee, 1e-6));
    });

    test('UTC and local day labels name the same day', () {
      final local = _review(intake: _daily(tdee - 100));
      final utc = _review(
        intake: [
          for (final d in _daily(tdee - 100))
            (
              day: DateTime.utc(d.day.year, d.day.month, d.day.day),
              value: d.value,
            ),
        ],
      );

      expect(utc, local);
    });
  });

  group('data requirements', () {
    test('an empty log reports everything as missing', () {
      final review = _review(intake: [], weights: []) as AdaptiveGoalNeedsData;

      expect(review.loggedDays, 0);
      expect(review.weighIns, 0);
      expect(review.weighInSpanDays, 0);
      expect(review.needsRecentWeighIn, isTrue);
    });

    test('one logged day short is not enough, the exact number is', () {
      expect(
        _review(intake: _daily(tdee, to: 13)),
        isA<AdaptiveGoalNeedsData>(),
      );
      expect(_review(intake: _daily(tdee, to: 14)), isA<AdaptiveGoalOnTrack>());
    });

    test('weigh-ins crowded into a few days are not a trend', () {
      final review = _review(weights: _weights(days: 10));

      expect((review as AdaptiveGoalNeedsData).weighInSpanDays, 10);
    });

    test('a trend that ended over a week ago is not current', () {
      final review = _review(
        weights: [
          for (final w in _weights())
            if (!w.day.isAfter(_daysAgo(8))) w,
        ],
      );

      expect((review as AdaptiveGoalNeedsData).needsRecentWeighIn, isTrue);
    });

    test('non-finite values are ignored', () {
      final review = _review(
        intake: [
          ..._daily(tdee, to: 20),
          (day: _daysAgo(21), value: double.nan),
        ],
        weights: [..._weights(step: 2), (day: _daysAgo(1), value: double.nan)],
        adjustment: double.nan,
      );

      expect(review, isA<AdaptiveGoalOnTrack>());
    });
  });

  group('limits', () {
    test('one review moves the goal by 200 kcal at most', () {
      final up = _review(intake: _daily(tdee + 500)) as AdaptiveGoalProposal;
      final down = _review(intake: _daily(tdee - 500)) as AdaptiveGoalProposal;

      expect(up.changeKcal, 200);
      expect(up.isPartial, isTrue);
      expect(down.changeKcal, -200);
      expect(down.isPartial, isTrue);
    });

    test('a small difference leaves the goal alone', () {
      expect(_review(intake: _daily(tdee + 45)), isA<AdaptiveGoalOnTrack>());
    });

    test('the goal is not lowered past the recommended minimum', () {
      // Brings the current goal to 80 kcal above the 1500 kcal minimum.
      final user = _user(weeklyGoalKg: -(tdee - 1580) / 1100);
      final review =
          _review(user: user, intake: _daily(tdee - 300))
              as AdaptiveGoalProposal;

      expect(review.currentGoalKcal, closeTo(1580, 1e-6));
      expect(review.proposedGoalKcal, greaterThanOrEqualTo(1500));
      expect(review.proposedGoalKcal, lessThan(1510));
    });

    test('a goal at or below the minimum can only go up', () {
      final user = _user(weeklyGoalKg: -(tdee - 1400) / 1100);

      expect(
        _review(user: user, intake: _daily(tdee - 300)),
        _blocked(AdaptiveGoalBlock.minimumReached),
      );
      expect(
        _review(user: user, intake: _daily(tdee + 300)),
        isA<AdaptiveGoalProposal>(),
      );
    });

    test('an underweight user is never given a lower goal', () {
      final user = _user(weightKg: 55, weeklyGoalKg: 0.5);
      final formula = CalorieGoalCalc.getTdee(user);

      expect(
        _review(user: user, intake: _daily(formula - 200)),
        _blocked(AdaptiveGoalBlock.underweight),
      );
      expect(
        _review(user: user, intake: _daily(formula + 200)),
        isA<AdaptiveGoalProposal>(),
      );
    });

    test('the adjustment stays inside the range settings accept', () {
      expect(
        _review(intake: _daily(tdee + 1200), adjustment: 1000),
        _blocked(AdaptiveGoalBlock.adjustmentLimit),
      );
    });

    test('under 19 the adult formula does not apply', () {
      expect(
        _review(user: _user(age: 17)),
        _blocked(AdaptiveGoalBlock.underAge),
      );
    });

    test('scattered weigh-ins are not read as a trend', () {
      final review = _review(
        weights: [
          for (final (i, w) in _weights(step: 4).indexed)
            (day: w.day, value: w.value + (i.isEven ? 1.5 : -1.5)),
        ],
      );

      expect(review, _blocked(AdaptiveGoalBlock.noisyWeight));
    });

    test('an estimate far from the formula is not trusted', () {
      expect(
        _review(weights: _weights(kgPerWeek: 2)),
        _blocked(AdaptiveGoalBlock.implausible),
      );
    });
  });

  group('review pause', () {
    test('lasts seven days after a change', () {
      final paused = _review(
        intake: _daily(tdee - 200),
        lastAppliedDay: _daysAgo(6),
      );

      expect(
        (paused as AdaptiveGoalCoolingDown).nextReviewDay,
        DateTime(2026, 11, 11),
      );
      expect(
        _review(intake: _daily(tdee - 200), lastAppliedDay: _daysAgo(7)),
        isA<AdaptiveGoalProposal>(),
      );
    });

    test('a date in the future does not lock the review', () {
      expect(
        _review(intake: _daily(tdee - 200), lastAppliedDay: _daysAgo(-400)),
        isA<AdaptiveGoalProposal>(),
      );
    });
  });
}
