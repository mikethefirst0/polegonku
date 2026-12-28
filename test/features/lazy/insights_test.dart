import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/features/lazy/insights.dart';

void main() {
  final ru = lookupS(const Locale('ru'));
  final en = lookupS(const Locale('en'));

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
    expect(swapTip(ru, r.first.name, r.first.weeklyKcal), contains('фрукт'));
    expect(r.length, 2);
  });

  test('tips follow the locale and unknown foods use the portion fallback', () {
    expect(swapTip(en, 'Orange juice', 700), contains('fruit'));
    expect(swapTip(en, 'Orange juice', 700), isNot(contains('фрукт')));
    expect(swapTip(en, 'Buckwheat', 500), contains('20%'));
    expect(swapTip(en, 'Buckwheat', 500), contains('100 kcal'));
    expect(swapTip(ru, 'Гречка', 500), contains('20 %'));
    expect(swapTip(ru, 'Гречка', 500), contains('100 ккал'));
  });
}
