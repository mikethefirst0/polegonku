import 'package:opennutritracker/generated/l10n.dart';

/// «Еда не враг»: миф → что говорят доказательства → уровень доказательности.
/// A — метаанализы РКИ / сильный консенсус, B — отдельные РКИ или крупные
/// когортные исследования, C — ограниченные данные.
class FoodMyth {
  final String myth;
  final String evidence;
  final String level;
  const FoodMyth(this.myth, this.evidence, this.level);
}

List<FoodMyth> foodMyths(S s) => <FoodMyth>[
  FoodMyth(s.lazyMythAfterSixTitle, s.lazyMythAfterSixEvidence, 'B'),
  FoodMyth(s.lazyMythCarbsTitle, s.lazyMythCarbsEvidence, 'A'),
  FoodMyth(s.lazyMythSweetsTitle, s.lazyMythSweetsEvidence, 'B'),
  FoodMyth(s.lazyMythFatBurningTitle, s.lazyMythFatBurningEvidence, 'A'),
  FoodMyth(s.lazyMythDetoxTitle, s.lazyMythDetoxEvidence, 'A'),
  FoodMyth(s.lazyMythBadDayTitle, s.lazyMythBadDayEvidence, 'A'),
  FoodMyth(
    s.lazyMythUltraProcessedTitle,
    s.lazyMythUltraProcessedEvidence,
    'B',
  ),
  FoodMyth(s.lazyMythHungerTitle, s.lazyMythHungerEvidence, 'B'),
  FoodMyth(s.lazyMythBreakfastTitle, s.lazyMythBreakfastEvidence, 'A'),
  FoodMyth(s.lazyMythFruitTitle, s.lazyMythFruitEvidence, 'B'),
  FoodMyth(s.lazyMythSpeedTitle, s.lazyMythSpeedEvidence, 'B'),
  FoodMyth(s.lazyMythPlateauTitle, s.lazyMythPlateauEvidence, 'B'),
];
