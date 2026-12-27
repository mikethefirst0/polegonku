import 'package:equatable/equatable.dart';

/// Daily energy expenditure observed from the diary and the weight log.
class ExpenditureEstimate extends Equatable {
  /// Everything the user burned per day, logged workouts included.
  final double observedKcal;

  /// Mean of the diary days that count as fully logged.
  final double averageIntakeKcal;

  /// Mean logged activity per calendar day. The daily goal adds today's
  /// activities on top, so this share must not also be in its base.
  final double averageActivityKcal;

  /// Slope of the weight log, kg per week. Negative while losing.
  final double weeklyWeightChangeKg;

  /// One standard error of [observedKcal] coming from the weight readings.
  final double uncertaintyKcal;

  final int loggedDays;
  final int weighIns;

  const ExpenditureEstimate({
    required this.observedKcal,
    required this.averageIntakeKcal,
    required this.averageActivityKcal,
    required this.weeklyWeightChangeKg,
    required this.uncertaintyKcal,
    required this.loggedDays,
    required this.weighIns,
  });

  /// Expenditure without logged activities: what the goal's TDEE stands for.
  double get baseKcal => observedKcal - averageActivityKcal;

  @override
  List<Object?> get props => [
    observedKcal,
    averageIntakeKcal,
    averageActivityKcal,
    weeklyWeightChangeKg,
    uncertaintyKcal,
    loggedDays,
    weighIns,
  ];
}

/// Outcome of reviewing the calorie goal against observed expenditure.
sealed class AdaptiveGoalReview extends Equatable {
  const AdaptiveGoalReview();

  @override
  List<Object?> get props => [];
}

/// Not enough recent records yet. The counts let the UI say what is missing.
class AdaptiveGoalNeedsData extends AdaptiveGoalReview {
  final int loggedDays;
  final int requiredLoggedDays;
  final int weighIns;
  final int requiredWeighIns;

  /// Days between the first and the last weigh-in of the window.
  final int weighInSpanDays;
  final int requiredWeighInSpanDays;

  /// The newest weigh-in is too old to describe the current trend.
  final bool needsRecentWeighIn;

  const AdaptiveGoalNeedsData({
    required this.loggedDays,
    required this.requiredLoggedDays,
    required this.weighIns,
    required this.requiredWeighIns,
    required this.weighInSpanDays,
    required this.requiredWeighInSpanDays,
    required this.needsRecentWeighIn,
  });

  @override
  List<Object?> get props => [
    loggedDays,
    requiredLoggedDays,
    weighIns,
    requiredWeighIns,
    weighInSpanDays,
    requiredWeighInSpanDays,
    needsRecentWeighIn,
  ];
}

enum AdaptiveGoalBlock {
  /// The formula behind the goal is for adults only.
  underAge,

  /// Weight readings scatter too much to read a trend from.
  noisyWeight,

  /// The estimate is too far from the formula to be real, which points at
  /// incomplete diary days or a mistyped weight.
  implausible,

  /// Lowering the goal would take it under the recommended daily minimum.
  minimumReached,

  /// The user is underweight, so the goal is never lowered.
  underweight,

  /// The manual adjustment is already at the end of its allowed range.
  adjustmentLimit,
}

/// There is enough data, but the goal must not be changed.
class AdaptiveGoalBlocked extends AdaptiveGoalReview {
  final AdaptiveGoalBlock reason;

  const AdaptiveGoalBlocked(this.reason);

  @override
  List<Object?> get props => [reason];
}

/// The goal was adapted recently; the trend has to respond to it first.
class AdaptiveGoalCoolingDown extends AdaptiveGoalReview {
  final ExpenditureEstimate estimate;
  final DateTime nextReviewDay;

  const AdaptiveGoalCoolingDown(this.estimate, this.nextReviewDay);

  @override
  List<Object?> get props => [estimate, nextReviewDay];
}

/// The current goal already matches observed expenditure.
class AdaptiveGoalOnTrack extends AdaptiveGoalReview {
  final ExpenditureEstimate estimate;

  const AdaptiveGoalOnTrack(this.estimate);

  @override
  List<Object?> get props => [estimate];
}

/// A change the user can accept. Nothing is applied without confirmation.
class AdaptiveGoalProposal extends AdaptiveGoalReview {
  final ExpenditureEstimate estimate;

  /// The adjustment stored now and the one that would replace it.
  final double currentAdjustmentKcal;
  final double proposedAdjustmentKcal;

  /// The daily goal before today's activities, now and after accepting.
  final double currentGoalKcal;
  final double proposedGoalKcal;

  /// True when the full correction is larger than one review may make.
  final bool isPartial;

  const AdaptiveGoalProposal({
    required this.estimate,
    required this.currentAdjustmentKcal,
    required this.proposedAdjustmentKcal,
    required this.currentGoalKcal,
    required this.proposedGoalKcal,
    required this.isPartial,
  });

  double get changeKcal => proposedAdjustmentKcal - currentAdjustmentKcal;

  @override
  List<Object?> get props => [
    estimate,
    currentAdjustmentKcal,
    proposedAdjustmentKcal,
    currentGoalKcal,
    proposedGoalKcal,
    isPartial,
  ];
}
