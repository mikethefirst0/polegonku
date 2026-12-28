import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

/// Прогноз по целевому весу на основе сглаженного тренда.
class GoalForecast {
  /// Сколько осталось до цели по тренду, кг (всегда неотрицательное).
  final double remainingKg;

  /// Цель достигнута (тренд в пределах [goalToleranceKg] от цели или за ней).
  final bool reached;

  /// Недель до цели при текущем темпе; null — тренд не идёт к цели
  /// или данных мало.
  final int? weeks;
  final DateTime? eta;

  /// Темп снижения выше 1 % массы тела в неделю.
  final bool tooFast;

  const GoalForecast({
    required this.remainingKg,
    required this.reached,
    this.weeks,
    this.eta,
    this.tooFast = false,
  });
}

const goalToleranceKg = 0.2;

/// Прогноз дальше этого срока не показываем: он ничего не значит.
const _maxWeeks = 156;

/// [startKg] — вес, с которого человек шёл к цели: нужен, чтобы понять,
/// худеет он или набирает. Если неизвестен, берётся первое взвешивание.
GoalForecast? goalForecast(
  List<TrendPoint> trend,
  double? targetKg, {
  double? startKg,
}) {
  if (trend.isEmpty || targetKg == null || targetKg <= 0) return null;
  final last = trend.last;
  final current = last.trendKg;
  final losing = (startKg ?? trend.first.weightKg) >= targetKg;
  final remaining = losing ? current - targetKg : targetKg - current;
  if (remaining <= goalToleranceKg) {
    return GoalForecast(
      remainingKg: remaining < 0 ? 0 : remaining,
      reached: true,
    );
  }
  final weekly = weeklyTrendChange(trend);
  // Скорость в сторону цели, кг в неделю.
  final pace = weekly == null ? 0.0 : (losing ? -weekly : weekly);
  final tooFast = losing && pace > current * 0.01;
  if (pace < 0.05) {
    return GoalForecast(remainingKg: remaining, reached: false);
  }
  final weeks = (remaining / pace).ceil();
  if (weeks > _maxWeeks) {
    return GoalForecast(
      remainingKg: remaining,
      reached: false,
      tooFast: tooFast,
    );
  }
  return GoalForecast(
    remainingKg: remaining,
    reached: false,
    weeks: weeks,
    eta: last.date.add(Duration(days: weeks * 7)),
    tooFast: tooFast,
  );
}

String _monthIn(S s, int month) => switch (month) {
  1 => s.lazyTrendEtaJan,
  2 => s.lazyTrendEtaFeb,
  3 => s.lazyTrendEtaMar,
  4 => s.lazyTrendEtaApr,
  5 => s.lazyTrendEtaMay,
  6 => s.lazyTrendEtaJun,
  7 => s.lazyTrendEtaJul,
  8 => s.lazyTrendEtaAug,
  9 => s.lazyTrendEtaSep,
  10 => s.lazyTrendEtaOct,
  11 => s.lazyTrendEtaNov,
  _ => s.lazyTrendEtaDec,
};

/// «в марте», а для другого года — «в марте 2028».
String etaLabel(S s, DateTime eta, DateTime now) {
  final month = _monthIn(s, eta.month);
  return eta.year == now.year ? month : s.lazyTrendEtaWithYear(month, eta.year);
}
