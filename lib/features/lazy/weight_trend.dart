/// Exponentially smoothed weight trend (Hacker's Diet style).
/// T_n = T_{n-1} + alpha * (W_n - T_{n-1}), alpha = 0.1 per daily entry.
class TrendPoint {
  final DateTime date;
  final double weightKg;
  final double trendKg;
  const TrendPoint(this.date, this.weightKg, this.trendKg);
}

List<TrendPoint> emaTrend(
  List<(DateTime, double)> entries, {
  double alpha = 0.1,
}) {
  final sorted = [...entries]..sort((a, b) => a.$1.compareTo(b.$1));
  final out = <TrendPoint>[];
  double? t;
  for (final (d, w) in sorted) {
    t = t == null ? w : t + alpha * (w - t);
    out.add(TrendPoint(d, w, t));
  }
  return out;
}

/// Weekly change of the trend over the last [days] (kg/week), null if too few points.
double? weeklyTrendChange(List<TrendPoint> points, {int days = 14}) {
  if (points.length < 2) return null;
  final last = points.last;
  final from = last.date.subtract(Duration(days: days));
  final base = points.lastWhere(
    (p) => !p.date.isAfter(from),
    orElse: () => points.first,
  );
  final spanDays = last.date.difference(base.date).inDays;
  if (spanDays < 3) return null;
  return (last.trendKg - base.trendKg) / spanDays * 7;
}
