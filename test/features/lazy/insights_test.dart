import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/insights.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

void main() {
  final d0 = DateTime(2026, 1, 1);

  test('stable weight → TDEE equals average intake', () {
    final trend = emaTrend([
      for (var i = 0; i < 22; i++) (d0.add(Duration(days: i)), 80.0),
    ]);
    final kcal = [
      for (var i = 0; i < 22; i++) (d0.add(Duration(days: i)), 2200.0),
    ];
    final r = adaptiveTdee(kcal, trend)!;
    expect(r.tdee, closeTo(2200, 1));
  });

  test('losing weight → TDEE above intake', () {
    final trend = [
      for (var i = 0; i < 22; i++)
        TrendPoint(d0.add(Duration(days: i)), 0, 80 - i * 0.05),
    ];
    final kcal = [
      for (var i = 0; i < 22; i++) (d0.add(Duration(days: i)), 1800.0),
    ];
    final r = adaptiveTdee(kcal, trend)!;
    expect(r.tdee, closeTo(1800 + 0.05 * 7700, 1));
  });

  test('too few logged days → null', () {
    final trend = emaTrend([
      for (var i = 0; i < 22; i++) (d0.add(Duration(days: i)), 80.0),
    ]);
    expect(adaptiveTdee([(d0, 2000)], trend), isNull);
  });

  test('top sources with keyword swap', () {
    final now = DateTime(2026, 1, 8);
    final r = topCalorieSources([
      ('Апельсиновый сок', DateTime(2026, 1, 7), 500),
      ('Апельсиновый сок', DateTime(2026, 1, 6), 500),
      ('Гречка', DateTime(2026, 1, 7), 300),
      ('Старое', DateTime(2025, 12, 1), 9999),
    ], now: now);
    expect(r.first.name, 'Апельсиновый сок');
    expect(r.first.weeklyKcal, 1000);
    expect(r.first.tip, contains('фрукт'));
    expect(r.length, 2);
  });
}
