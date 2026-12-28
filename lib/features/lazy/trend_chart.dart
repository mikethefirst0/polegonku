import 'package:fl_chart/fl_chart.dart';
import 'package:flutter/material.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Компактный график: точки — взвешивания, линия — сглаженный тренд (60 дней).
class TrendChart extends StatelessWidget {
  final List<TrendPoint> points;
  const TrendChart({super.key, required this.points});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final from = points.last.date.subtract(const Duration(days: 60));
    final pts = points.where((p) => !p.date.isBefore(from)).toList();
    if (pts.length < 2) return const SizedBox.shrink();
    final x0 = pts.first.date;
    double x(DateTime d) => d.difference(x0).inHours / 24;
    final ys = [
      for (final p in pts) ...[p.weightKg, p.trendKg],
    ];
    final minY = (ys.reduce((a, b) => a < b ? a : b) - 0.5).floorToDouble();
    final maxY = (ys.reduce((a, b) => a > b ? a : b) + 0.5).ceilToDouble();
    final range = maxY - minY;
    final double interval = range <= 4
        ? 1
        : (range <= 10 ? 2 : (range / 4).ceilToDouble());
    final labelStyle = Theme.of(context).textTheme.labelSmall;
    return Semantics(
      label: S.of(context).lazyTrendChartSemantics,
      // Числа осей fl_chart попадают в семантику отдельными узлами и без
      // подписи ничего не значат для скринридера — оставляем одну подпись.
      child: ExcludeSemantics(
        child: SizedBox(
          height: 140,
          child: LineChart(
            LineChartData(
              minY: minY,
              maxY: maxY,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              titlesData: FlTitlesData(
                topTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                rightTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                bottomTitles: const AxisTitles(
                  sideTitles: SideTitles(showTitles: false),
                ),
                leftTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 34,
                    interval: interval,
                    getTitlesWidget: (value, meta) =>
                        value == meta.min || value == meta.max
                        ? const SizedBox.shrink()
                        : Text(
                            value.round().toString(),
                            maxLines: 1,
                            style: labelStyle,
                          ),
                  ),
                ),
              ),
              lineTouchData: const LineTouchData(enabled: false),
              lineBarsData: [
                LineChartBarData(
                  spots: [for (final p in pts) FlSpot(x(p.date), p.weightKg)],
                  barWidth: 0,
                  color: Colors.transparent,
                  dotData: FlDotData(
                    getDotPainter: (_, _, _, _) =>
                        FlDotCirclePainter(radius: 2.5, color: scheme.outline),
                  ),
                ),
                LineChartBarData(
                  spots: [for (final p in pts) FlSpot(x(p.date), p.trendKg)],
                  isCurved: true,
                  barWidth: 3,
                  color: scheme.primary,
                  dotData: const FlDotData(show: false),
                  belowBarData: BarAreaData(
                    show: true,
                    color: scheme.primary.withValues(alpha: 0.08),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
