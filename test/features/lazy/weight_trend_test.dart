import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

void main() {
  test('ema smooths and starts at first value', () {
    final d = DateTime(2026, 1, 1);
    final p = emaTrend([(d, 100), (d.add(const Duration(days: 1)), 90)]);
    expect(p.first.trendKg, 100);
    expect(p.last.trendKg, closeTo(99, 1e-9));
  });
  test('weekly change negative on steady loss', () {
    final d = DateTime(2026, 1, 1);
    final p = emaTrend([
      for (var i = 0; i < 30; i++) (d.add(Duration(days: i)), 100 - i * 0.1),
    ]);
    expect(weeklyTrendChange(p)!, lessThan(0));
  });
}
