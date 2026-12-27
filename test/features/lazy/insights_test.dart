import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/insights.dart';

void main() {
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
