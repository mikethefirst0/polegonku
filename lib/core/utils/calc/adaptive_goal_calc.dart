import 'dart:math';

import 'package:opennutritracker/core/domain/entity/adaptive_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/utils/bounds/ranges_const.dart';
import 'package:opennutritracker/core/utils/calc/bmi_calc.dart';
import 'package:opennutritracker/core/utils/calc/calorie_goal_calc.dart';

/// A value filed under a calendar day. Only the date of [day] is used.
typedef DayValue = ({DateTime day, double value});

/// Compares the formula-based calorie goal with what the diary and the
/// weight log show, and proposes a correction to the user's kcal adjustment.
///
/// Expenditure = mean intake - weight slope * 7700 kcal/kg. The slope is a
/// least-squares fit over raw weigh-ins rather than the smoothed trend: an
/// exponential average lags behind a change and would understate it.
///
/// Every limit here errs towards leaving the goal alone. A proposal is only
/// made from complete, recent data, moves in small steps, and never lowers
/// the goal below the recommended minimum.
class AdaptiveGoalCalc {
  static const int windowDays = 28;
  static const int minLoggedDays = 14;
  static const int minWeighIns = 6;
  static const int minWeighInSpanDays = 14;
  static const int maxWeighInAgeDays = 7;
  static const int reviewIntervalDays = 7;

  static const double kcalPerKg = 7700;

  /// A diary day below this share of the formula TDEE is taken as only
  /// partly logged. Counting it would understate expenditure and push the
  /// goal down.
  static const double minLoggedShareOfTdee = 0.5;

  static const double maxUncertaintyKcal = 250;
  static const double minPlausibleShareOfTdee = 0.6;
  static const double maxPlausibleShareOfTdee = 1.5;

  /// Differences below this are within day-to-day noise.
  static const double minChangeKcal = 50;
  static const double maxChangeKcal = 200;
  static const double _roundToKcal = 10;

  /// The range the kcal adjustment dialog and the backup format accept.
  static const double maxAdjustmentKcal = 1000;

  /// [today] is the current logical day. It is excluded from [intake] and
  /// [activity] because it is not over yet, but a weigh-in from today counts.
  static AdaptiveGoalReview review({
    required UserEntity user,
    required DateTime today,
    required List<DayValue> intake,
    required List<DayValue> weights,
    required List<DayValue> activity,
    required double currentAdjustmentKcal,
    DateTime? lastAppliedDay,
  }) {
    if (user.age < Ranges.adultEquationAgeYears) {
      return const AdaptiveGoalBlocked(AdaptiveGoalBlock.underAge);
    }

    // Days before [today]: 0 is today, 1..windowDays are the full days.
    int ageOf(DayValue v) => _dayNumber(today) - _dayNumber(v.day);
    bool isFullDay(DayValue v) =>
        v.value.isFinite && ageOf(v) >= 1 && ageOf(v) <= windowDays;

    final formulaTdee = CalorieGoalCalc.getTdee(user);
    final logged = [
      for (final d in intake)
        if (isFullDay(d) && d.value >= formulaTdee * minLoggedShareOfTdee)
          d.value,
    ];
    final readings = [
      for (final w in weights)
        if (w.value.isFinite &&
            w.value > 0 &&
            ageOf(w) >= 0 &&
            ageOf(w) <= windowDays)
          (x: -ageOf(w).toDouble(), y: w.value),
    ];
    final span = readings.isEmpty
        ? 0
        : (readings.map((r) => r.x).reduce(max) -
                  readings.map((r) => r.x).reduce(min))
              .round();
    final hasRecentWeighIn = readings.any((r) => -r.x <= maxWeighInAgeDays);
    if (logged.length < minLoggedDays ||
        readings.length < minWeighIns ||
        span < minWeighInSpanDays ||
        !hasRecentWeighIn) {
      return AdaptiveGoalNeedsData(
        loggedDays: logged.length,
        requiredLoggedDays: minLoggedDays,
        weighIns: readings.length,
        requiredWeighIns: minWeighIns,
        weighInSpanDays: span,
        requiredWeighInSpanDays: minWeighInSpanDays,
        needsRecentWeighIn: !hasRecentWeighIn,
      );
    }

    final fit = _fitLine(readings);
    final uncertainty = fit.slopeError * kcalPerKg;
    if (uncertainty > maxUncertaintyKcal) {
      return const AdaptiveGoalBlocked(AdaptiveGoalBlock.noisyWeight);
    }

    final averageIntake = _sum(logged) / logged.length;
    final estimate = ExpenditureEstimate(
      observedKcal: averageIntake - fit.slope * kcalPerKg,
      averageIntakeKcal: averageIntake,
      averageActivityKcal:
          _sum([
            for (final a in activity)
              if (isFullDay(a)) a.value,
          ]) /
          windowDays,
      weeklyWeightChangeKg: fit.slope * 7,
      uncertaintyKcal: uncertainty,
      loggedDays: logged.length,
      weighIns: readings.length,
    );
    if (estimate.baseKcal < formulaTdee * minPlausibleShareOfTdee ||
        estimate.baseKcal > formulaTdee * maxPlausibleShareOfTdee) {
      return const AdaptiveGoalBlocked(AdaptiveGoalBlock.implausible);
    }

    if (lastAppliedDay != null) {
      final elapsed = _dayNumber(today) - _dayNumber(lastAppliedDay);
      // A date in the future means the clock was moved back; waiting for it
      // could lock the review for years.
      if (elapsed >= 0 && elapsed < reviewIntervalDays) {
        return AdaptiveGoalCoolingDown(
          estimate,
          DateTime(
            lastAppliedDay.year,
            lastAppliedDay.month,
            lastAppliedDay.day + reviewIntervalDays,
          ),
        );
      }
    }

    return _propose(
      user: user,
      estimate: estimate,
      formulaTdee: formulaTdee,
      currentAdjustment: currentAdjustmentKcal.isFinite
          ? currentAdjustmentKcal
          : 0,
    );
  }

  static AdaptiveGoalReview _propose({
    required UserEntity user,
    required ExpenditureEstimate estimate,
    required double formulaTdee,
    required double currentAdjustment,
  }) {
    final wanted = estimate.baseKcal - formulaTdee - currentAdjustment;
    if (wanted.abs() < minChangeKcal) return AdaptiveGoalOnTrack(estimate);

    if (wanted < 0 && BMICalc.getBMI(user) < BMICalc.healthyBmiMin) {
      return const AdaptiveGoalBlocked(AdaptiveGoalBlock.underweight);
    }

    var change = _round(wanted.clamp(-maxChangeKcal, maxChangeKcal));
    final isPartial = wanted.abs() > maxChangeKcal;

    final room = wanted < 0
        ? maxAdjustmentKcal + currentAdjustment
        : maxAdjustmentKcal - currentAdjustment;
    if (room < change.abs()) {
      return const AdaptiveGoalBlocked(AdaptiveGoalBlock.adjustmentLimit);
    }

    final currentGoal = CalorieGoalCalc.getTotalKcalGoal(
      user,
      0,
      kcalUserAdjustment: currentAdjustment,
      caloriesTaperEnabled: user.caloriesTaperEnabled,
    );
    if (change < 0) {
      final floor = CalorieGoalCalc.recommendedDailyKcalFloor(
        gender: user.gender,
        caloriesProfile: user.caloriesProfile,
      );
      final lowestChange =
          ((floor - currentGoal) / _roundToKcal).ceil() * _roundToKcal;
      change = max(change, lowestChange);
      if (change > -minChangeKcal) {
        return const AdaptiveGoalBlocked(AdaptiveGoalBlock.minimumReached);
      }
    }

    return AdaptiveGoalProposal(
      estimate: estimate,
      currentAdjustmentKcal: currentAdjustment,
      proposedAdjustmentKcal: currentAdjustment + change,
      currentGoalKcal: currentGoal,
      proposedGoalKcal: currentGoal + change,
      isPartial: isPartial,
    );
  }

  /// Least-squares slope and its standard error. Needs three or more points
  /// that do not all share one x, which the data checks guarantee.
  static ({double slope, double slopeError}) _fitLine(
    List<({double x, double y})> points,
  ) {
    final n = points.length;
    final meanX = _sum(points.map((p) => p.x)) / n;
    final meanY = _sum(points.map((p) => p.y)) / n;
    final sxx = _sum(points.map((p) => pow(p.x - meanX, 2).toDouble()));
    final sxy = _sum(points.map((p) => (p.x - meanX) * (p.y - meanY)));
    final slope = sxy / sxx;
    final residual = _sum(
      points.map((p) => pow(p.y - meanY - slope * (p.x - meanX), 2).toDouble()),
    );
    return (slope: slope, slopeError: sqrt(residual / (n - 2) / sxx));
  }

  static double _sum(Iterable<double> values) =>
      values.fold(0, (total, value) => total + value);

  static double _round(double kcal) =>
      (kcal / _roundToKcal).round() * _roundToKcal;

  /// Calendar days since the epoch. UTC, so a daylight-saving change does
  /// not make a day 23 hours long and drop it.
  static int _dayNumber(DateTime day) =>
      DateTime.utc(day.year, day.month, day.day).millisecondsSinceEpoch ~/
      Duration.millisecondsPerDay;
}
