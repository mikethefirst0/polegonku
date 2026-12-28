import 'package:opennutritracker/core/data/repository/config_repository.dart';
import 'package:opennutritracker/core/data/repository/tracked_day_repository.dart';
import 'package:opennutritracker/core/data/repository/user_activity_repository.dart';
import 'package:opennutritracker/core/data/repository/user_repository.dart';
import 'package:opennutritracker/core/data/repository/weight_log_repository.dart';
import 'package:opennutritracker/core/domain/entity/adaptive_goal_entity.dart';
import 'package:opennutritracker/core/utils/calc/adaptive_goal_calc.dart';
import 'package:opennutritracker/core/utils/calc/day_boundary_calc.dart';
import 'package:opennutritracker/core/utils/tracked_day_lock.dart';

/// Reviews the calorie goal against observed expenditure and, once the user
/// agrees, stores the correction as their kcal adjustment.
class AdaptiveGoalUsecase {
  final UserRepository _userRepository;
  final ConfigRepository _configRepository;
  final TrackedDayRepository _trackedDayRepository;
  final WeightLogRepository _weightLogRepository;
  final UserActivityRepository _userActivityRepository;

  AdaptiveGoalUsecase(
    this._userRepository,
    this._configRepository,
    this._trackedDayRepository,
    this._weightLogRepository,
    this._userActivityRepository,
  );

  Future<AdaptiveGoalReview> review() async => (await _review()).review;

  /// Stores [proposal] and starts the pause before the next review.
  ///
  /// Returns false, writing nothing, when the proposal no longer holds: the
  /// profile was switched, or a record behind it changed while the user was
  /// deciding. The caller should then show a fresh [review].
  ///
  /// Like any other change of the adjustment, today's tracked-day goal has
  /// to be refreshed afterwards (`SettingsBloc.updateTrackedDay`).
  Future<bool> apply(AdaptiveGoalProposal proposal) async {
    final applied = await withTrackedDayLockOnProfile(() async {
      final current = await _review();
      if (current.review != proposal) return false;
      await _configRepository.setConfigAdaptiveKcalAdjustment(
        proposal.proposedAdjustmentKcal,
        appliedDay: current.today,
      );
      return true;
    });
    return applied ?? false;
  }

  Future<({AdaptiveGoalReview review, DateTime today})> _review() async {
    final user = await _userRepository.getUserData();
    final config = await _configRepository.getConfig();
    final offset = config.dayStartOffsetTotalMinutes;
    final today = DayBoundaryCalc.currentLogicalDayMinutes(offset);
    // A day wider on both ends than the window: rows can carry a UTC or a
    // local midnight. The calculation filters by calendar date.
    final trackedDays = await _trackedDayRepository.getTrackedDayByRange(
      DateTime(
        today.year,
        today.month,
        today.day - AdaptiveGoalCalc.windowDays - 1,
      ),
      DateTime(today.year, today.month, today.day + 1),
    );
    final weights = await _weightLogRepository.getAllEntries();
    final activities = await _userActivityRepository.getAllUserActivityDBO();

    final review = AdaptiveGoalCalc.review(
      user: user,
      today: today,
      intake: [
        for (final d in trackedDays) (day: d.day, value: d.caloriesTracked),
      ],
      weights: [
        for (final w in weights) (day: w.filedDay ?? w.date, value: w.weightKg),
      ],
      activity: [
        for (final a in activities)
          (
            day: DayBoundaryCalc.dayLabelOf(a.date, offset),
            value: a.burnedKcal,
          ),
      ],
      currentAdjustmentKcal: config.userKcalAdjustment ?? 0,
      lastAppliedDay: config.adaptiveGoalAppliedDay,
    );
    return (review: review, today: today);
  }
}
