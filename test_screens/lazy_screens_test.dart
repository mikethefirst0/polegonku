// Снимки экранов вкладки «Легко» с настоящими шрифтами и темой приложения.
// Не входит в обычный `flutter test`; запуск:
//   flutter test test_screens --update-goldens
// Картинки появляются в test_screens/shots/.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/features/lazy/evidence_page.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/if_then_plans.dart';
import 'package:opennutritracker/features/lazy/measurements.dart';
import 'package:opennutritracker/features/lazy/portion_guide.dart';
import 'package:opennutritracker/features/lazy/insights.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/product_sets.dart';
import 'package:opennutritracker/features/lazy/week_summary.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

import '../test/features/lazy/l10n_harness.dart';

Future<void> _loadFonts() async {
  Future<ByteData> bytes(String path) async =>
      ByteData.view(File(path).readAsBytesSync().buffer);
  await (FontLoader('Nunito')..addFont(bytes('fonts/Nunito.ttf'))).load();
  final root = Platform.environment['FLUTTER_ROOT']!;
  await (FontLoader('MaterialIcons')..addFont(
        bytes(
          '$root/bin/cache/artifacts/material_fonts/materialicons-regular.otf',
        ),
      ))
      .load();
}

final _now = DateTime(2026, 12, 23);
final _trend = emaTrend([
  for (var i = 0; i < 40; i++)
    (
      DateTime(2026, 11, 14).add(Duration(days: i)),
      90 - i * 0.1 + (i % 3) * 0.4,
    ),
]);

Widget _lazy({
  required bool full,
  VoidCallback? onQuickPhoto,
  bool nextHabit = false,
}) => Scaffold(
  appBar: AppBar(title: const Text('Легко')),
  body: LazyView(
    now: _now,
    trend: full ? _trend : const [],
    tdee: full ? const AdaptiveTdee(2450, 2100, 18) : null,
    sources: full
        ? const [
            CalorieSource(
              'Апельсиновый сок',
              1400,
              'Целый фрукт вместо сока: та же сладость, меньше калорий и больше сытости.',
            ),
            CalorieSource(
              'Сыр российский 50 %',
              1250,
              'Сыр 15–17 % или зернёный творог: белка столько же, жира меньше.',
            ),
          ]
        : const [],
    weighedToday: nextHabit,
    habit: nextHabit
        ? const HabitState(habitId: 'photo', lastWeekDone: 5)
        : full
        ? const HabitState(
            habitId: 'walk',
            doneDays: {'2026-12-21', '2026-12-22'},
          )
        : const HabitState(),
    photosToday: full ? 2 : 0,
    targetKg: full ? 82 : null,
    onLogWeight: () {},
    week: full
        ? const WeekSummary(weighIns: 3, photos: 5, checkIns: 2, habitDays: 2)
        : const WeekSummary(),
    onQuickPhoto: onQuickPhoto ?? () {},
    onToggleHabitToday: () {},
    onPickHabit: (_) {},
  ),
);

void main() {
  setUpAll(_loadFonts);

  final shots = <String, (Widget, bool, double)>{
    'lazy_light': (_lazy(full: true), false, 2750),
    'portion': (const PortionGuidePage(), false, 1900),
    'plans': (
      const IfThenPlansPage(initialOwn: ['evening', 'overate']),
      false,
      2100,
    ),
    'waist': (
      Scaffold(
        appBar: AppBar(title: const Text('Замеры')),
        body: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            WaistCard(
              entries: [
                WaistEntry(DateTime(2026, 11, 1), 99),
                WaistEntry(DateTime(2026, 11, 28), 97.5),
                WaistEntry(DateTime(2026, 12, 20), 96.5),
              ],
              heightCm: 170,
              onAdd: () {},
            ),
          ],
        ),
      ),
      true,
      760,
    ),
    'lazy_empty_dark': (_lazy(full: false), true, 1900),
    'evidence': (const EvidencePage(), false, 2680),
    'lazy_next_habit': (_lazy(full: true, nextHabit: true), false, 1300),
    'evidence_dark': (const EvidencePage(), true, 2680),
    'products': (const ProductSetsPage(), false, 1500),
    'hunger': (const HungerCheckInPage(), false, 900),
    'movement': (const MicroActivitiesPage(), true, 1300),
  };

  for (final e in shots.entries) {
    testWidgets('shot ${e.key}', (tester) async {
      final (page, dark, height) = e.value;
      tester.view.physicalSize = Size(411 * 2, height * 2);
      tester.view.devicePixelRatio = 2;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        lazyApp(
          debugShowCheckedModeBanner: false,
          theme: buildAppTheme(dark ? AppPalette.dark : AppPalette.light),
          home: page,
        ),
      );
      await tester.pumpAndSettle();
      await expectLater(
        find.byType(MaterialApp),
        matchesGoldenFile('shots/${e.key}.png'),
      );
    });
  }
}
