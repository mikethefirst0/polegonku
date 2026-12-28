import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:opennutritracker/features/lazy/evidence_page.dart';
import 'package:opennutritracker/features/lazy/photo_diary_page.dart';
import 'package:opennutritracker/features/lazy/first_steps.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/if_then_plans.dart';
import 'package:opennutritracker/features/lazy/measurements.dart';
import 'package:opennutritracker/features/lazy/portion_guide.dart';
import 'package:opennutritracker/features/lazy/insights.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';
import 'package:opennutritracker/features/lazy/product_sets.dart';
import 'package:opennutritracker/features/lazy/support_page.dart';
import 'package:opennutritracker/features/lazy/trend_chart.dart';
import 'package:opennutritracker/features/lazy/week_summary.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';

import 'l10n_harness.dart';

final _now = DateTime(2026, 12, 23);
final _trend = emaTrend([
  for (var i = 0; i < 40; i++)
    (
      DateTime(2026, 11, 14).add(Duration(days: i)),
      90 - i * 0.1 + (i % 3) * 0.4,
    ),
]);

Widget _lazyView({
  bool full = true,
  VoidCallback? onToggle,
  VoidCallback? onQuickPhoto,
  ValueChanged<String>? onPick,
  VoidCallback? onLogWeight,
  VoidCallback? onOpenAdaptiveGoal,
  HabitState? habit,
  WeekSummary? week,
  bool weighedToday = false,
}) => Scaffold(
  body: LazyView(
    now: _now,
    trend: full ? _trend : const [],
    sources: full
        ? const [
            CalorieSource('Апельсиновый сок', 1400),
            CalorieSource('Сыр российский 50 %', 1250),
            CalorieSource('Шоколад молочный с орехами', 990),
          ]
        : const [],
    targetKg: full ? 82 : null,
    weighedToday: weighedToday,
    onLogWeight: onLogWeight ?? () {},
    habit:
        habit ??
        (full
            ? const HabitState(
                habitId: 'walk',
                doneDays: {'2026-12-21', '2026-12-22'},
              )
            : const HabitState()),
    photosToday: full ? 2 : 0,
    week:
        week ??
        (full
            ? const WeekSummary(
                weighIns: 3,
                photos: 5,
                checkIns: 2,
                habitDays: 2,
              )
            : const WeekSummary()),
    onQuickPhoto: onQuickPhoto ?? () {},
    onOpenAdaptiveGoal: onOpenAdaptiveGoal ?? () {},
    onToggleHabitToday: onToggle ?? () {},
    onPickHabit: onPick ?? (_) {},
  ),
);

/// Регрессия на «RenderFlex overflowed»: любой overflow в тесте — исключение.
/// Экраны прокручиваются до конца, чтобы проверить и то, что ниже первого экрана.
void main() {
  const sizes = [Size(320, 640), Size(411, 891), Size(800, 1280)];
  final pages = <String, Widget Function()>{
    'lazy tab with data': () => _lazyView(),
    'lazy tab empty': () => _lazyView(full: false),
    'lazy tab next habit': () => _lazyView(
      habit: const HabitState(habitId: 'photo', lastWeekDone: 5),
      weighedToday: true,
    ),
    'evidence': () => const EvidencePage(),
    'portion guide': () => const PortionGuidePage(),
    'if-then plans': () =>
        const IfThenPlansPage(initialOwn: ['evening', 'overate']),
    'measurements': () => const MeasurementsPage(),
    'waist card': () => Scaffold(
      body: SingleChildScrollView(
        child: WaistCard(
          entries: [
            WaistEntry(DateTime(2026, 11, 1), 99),
            WaistEntry(DateTime(2026, 12, 20), 96.5),
          ],
          heightCm: 170,
          onAdd: () {},
        ),
      ),
    ),
    'product sets': () => const ProductSetsPage(),
    'micro activities': () => const MicroActivitiesPage(),
    'support': () => const SupportPage(),
    'hunger check-in': () => const HungerCheckInPage(),
    'trend chart': () => Scaffold(body: TrendChart(points: _trend)),
  };

  for (final size in sizes) {
    for (final scale in [1.0, 1.3, 2.0]) {
      for (final e in pages.entries) {
        testWidgets('${e.key} fits ${size.width.toInt()}px @${scale}x', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            lazyApp(
              theme: ThemeData(useMaterial3: true),
              home: MediaQuery.withClampedTextScaling(
                minScaleFactor: scale,
                maxScaleFactor: scale,
                child: e.value(),
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          final scrollable = find.byType(Scrollable);
          if (scrollable.evaluate().isNotEmpty) {
            final position = tester
                .state<ScrollableState>(scrollable.first)
                .position;
            for (
              var i = 0;
              i < 80 && position.pixels < position.maxScrollExtent;
              i++
            ) {
              await tester.drag(scrollable.first, const Offset(0, -400));
              await tester.pumpAndSettle();
              expect(tester.takeException(), isNull);
            }
            expect(position.pixels, position.maxScrollExtent);
          }
        });
      }
    }
  }

  testWidgets('product shop sheet opens', (tester) async {
    await tester.pumpWidget(lazyApp(home: const ProductSetsPage()));
    await tester.tap(find.byTooltip('Где купить').first);
    await tester.pumpAndSettle();
    expect(find.text('Ozon'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('product sets speak English', (tester) async {
    tester.view.physicalSize = const Size(411, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const ProductSetsPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Useful and enjoyable'), findsOneWidget);
    expect(find.text('All'), findsOneWidget);
    expect(find.text('A sweet evening under 150 kcal'), findsNWidgets(2));
    expect(find.text('Dessert without the guilt'), findsOneWidget);
    expect(find.text('Sugar-free jelly'), findsOneWidget);
    expect(find.text('5–40 kcal per 100 g'), findsOneWidget);
    expect(find.text('Zefir marshmallow, 1–2 pieces'), findsOneWidget);
    expect(find.text('~30–35 kcal each'), findsOneWidget);
    expect(find.text('Protein snack'), findsNWidgets(2));
    expect(find.text('Drinks'), findsNWidgets(2));
    expect(
      find.text(
        'Calories are a typical range per 100 g. '
        'Check the exact value on the package or by barcode.',
      ),
      findsOneWidget,
    );
    expect(find.text('Полезно и приятно'), findsNothing);
    expect(find.text('Все'), findsNothing);
    expect(find.text('Сладкий вечер < 150 ккал'), findsNothing);
    expect(find.text('Желе без сахара'), findsNothing);
    expect(find.byTooltip('Где купить'), findsNothing);
    expect(find.byTooltip('Where to buy'), findsWidgets);

    await tester.tap(find.byTooltip('Where to buy').first);
    await tester.pumpAndSettle();
    expect(find.text('Ozon'), findsOneWidget);
    expect(
      find.text('Search for “желе без сахара” in a store'),
      findsOneWidget,
    );
    expect(find.bySemanticsIdentifier('products-shop-ozon'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('product sets keep Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const ProductSetsPage()));
    await tester.pumpAndSettle();
    expect(find.text('Полезно и приятно'), findsOneWidget);
    expect(find.text('Все'), findsOneWidget);
    expect(find.text('Сладкий вечер < 150 ккал'), findsNWidgets(2));
    expect(find.text('Десерт без чувства вины'), findsOneWidget);
    expect(find.text('Желе без сахара'), findsOneWidget);
    expect(find.text('5–40 ккал на 100 г'), findsOneWidget);
    expect(find.text('Зефир, 1–2 шт'), findsOneWidget);
    expect(find.text('~30–35 ккал за штуку'), findsOneWidget);
    expect(
      find.text(
        'Калорийность — типичный диапазон на 100 г. '
        'Точное значение смотрите на упаковке или по штрихкоду.',
      ),
      findsOneWidget,
    );
    expect(find.text('Useful and enjoyable'), findsNothing);
    expect(find.text('All'), findsNothing);
    expect(find.text('Sugar-free jelly'), findsNothing);
    expect(find.byTooltip('Где купить'), findsWidgets);
    expect(find.byTooltip('Where to buy'), findsNothing);

    await tester.tap(find.byTooltip('Где купить').first);
    await tester.pumpAndSettle();
    expect(find.text('Поиск «желе без сахара» в магазине'), findsOneWidget);
    expect(find.text('Ozon'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('product filter narrows the list and chips carry identifiers', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const ProductSetsPage()));
    await tester.pumpAndSettle();
    expect(find.bySemanticsIdentifier('products-list'), findsOneWidget);
    for (final id in [
      'products-filter-all',
      'products-filter-sweet',
      'products-filter-protein',
      'products-filter-crunchy',
      'products-filter-dinner',
      'products-filter-drinks',
    ]) {
      expect(find.bySemanticsIdentifier(id), findsOneWidget);
    }
    final drinks = find.bySemanticsIdentifier('products-filter-drinks');
    await tester.ensureVisible(drinks);
    await tester.pumpAndSettle();
    await tester.tap(drinks);
    await tester.pumpAndSettle();
    expect(find.text('Газировка zero'), findsOneWidget);
    expect(find.text('Желе без сахара'), findsNothing);
    final all = find.bySemanticsIdentifier('products-filter-all');
    await tester.ensureVisible(all);
    await tester.pumpAndSettle();
    await tester.tap(all);
    await tester.pumpAndSettle();
    expect(find.text('Желе без сахара'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('product filters and shop buttons keep 48dp touch targets', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const ProductSetsPage()));
    await tester.pumpAndSettle();
    final all = tester.getSize(
      find.bySemanticsIdentifier('products-filter-all'),
    );
    expect(all.height, greaterThanOrEqualTo(48));
    expect(all.width, greaterThanOrEqualTo(48));
    final buy = tester.getSize(find.byTooltip('Где купить').first);
    expect(buy.height, greaterThanOrEqualTo(48));
    expect(buy.width, greaterThanOrEqualTo(48));
    await tester.tap(find.byTooltip('Где купить').first);
    await tester.pumpAndSettle();
    for (final shop in ['ozon', 'wb', 'vkusvill']) {
      final size = tester.getSize(
        find.bySemanticsIdentifier('products-shop-$shop'),
      );
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    }
    expect(tester.takeException(), isNull);
  });

  test('product sets are localized in both locales', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));
    final ruSets = productSets(ru);
    final enSets = productSets(en);
    expect(ruSets, hasLength(5));
    expect(enSets, hasLength(5));
    expect(
      [for (final set in ruSets) set.id],
      [for (final set in enSets) set.id],
    );
    expect([for (final set in enSets) set.items.length], [5, 5, 4, 5, 4]);
    final cyrillic = RegExp(r'[А-Яа-яЁё]');
    for (var i = 0; i < enSets.length; i++) {
      final ruSet = ruSets[i];
      final enSet = enSets[i];
      expect(enSet.title, isNotEmpty);
      expect(enSet.subtitle, isNotEmpty);
      expect(enSet.title, isNot(ruSet.title));
      expect(enSet.subtitle, isNot(ruSet.subtitle));
      expect(cyrillic.hasMatch(enSet.title), isFalse);
      expect(cyrillic.hasMatch(enSet.subtitle), isFalse);
      for (var j = 0; j < enSet.items.length; j++) {
        final ruItem = ruSet.items[j];
        final enItem = enSet.items[j];
        expect(enItem.name, isNotEmpty);
        expect(enItem.name, isNot(ruItem.name));
        expect(cyrillic.hasMatch(enItem.name), isFalse);
        final enLabel = productKcalLabel(en, enItem);
        final ruLabel = productKcalLabel(ru, ruItem);
        expect(enLabel, contains('kcal'));
        expect(ruLabel, contains('ккал'));
        expect(cyrillic.hasMatch(enLabel), isFalse);
        // Shop queries stay Russian: Ozon, WB and VkusVill search Russian
        // catalogs.
        expect(enItem.query, ruItem.query);
        expect(cyrillic.hasMatch(enItem.query), isTrue);
      }
    }
    expect(
      productKcalLabel(ru, ruSets.first.items.first),
      '5–40 ккал на 100 г',
    );
    expect(
      productKcalLabel(en, enSets.first.items.first),
      '5–40 kcal per 100 g',
    );
    expect(productKcalLabel(en, enSets.first.items[2]), '~30–35 kcal each');
    expect(productKcalLabel(ru, ruSets.first.items[2]), '~30–35 ккал за штуку');
  });

  testWidgets('habit card marks today and opens the picker', (tester) async {
    var toggled = 0;
    String? picked;
    await tester.pumpWidget(
      lazyApp(
        home: _lazyView(onToggle: () => toggled++, onPick: (id) => picked = id),
      ),
    );
    expect(find.text('10 минут ходьбы после еды'), findsOneWidget);
    await tester.tap(find.text('Отметить сегодня'));
    expect(toggled, 1);
    await tester.tap(find.text('Сменить'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Овощи в двух приёмах пищи'));
    await tester.pumpAndSettle();
    expect(picked, 'veg');
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty state invites to pick a habit', (tester) async {
    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    expect(find.text('Выберите привычку недели'), findsOneWidget);
  });

  testWidgets('habit block speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Habit of the week'), findsOneWidget);
    expect(find.text('10-minute walk after a meal'), findsOneWidget);
    expect(
      find.text('Blunts the post-meal blood sugar rise and adds steps.'),
      findsOneWidget,
    );
    expect(find.text('Change'), findsOneWidget);
    expect(find.text('Mark today'), findsOneWidget);
    for (final day in ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun']) {
      expect(find.text(day), findsOneWidget);
    }
    expect(find.text('Привычка недели'), findsNothing);
    expect(find.text('10 минут ходьбы после еды'), findsNothing);
    expect(find.text('Сменить'), findsNothing);
    await tester.tap(find.text('Change'));
    await tester.pumpAndSettle();
    expect(find.text('Habit for this week'), findsOneWidget);
    expect(find.text('Weigh yourself in the morning'), findsOneWidget);
    expect(find.text('Привычка на эту неделю'), findsNothing);
    await tester.tap(find.text('Weigh yourself in the morning'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: _lazyView(
          habit: const HabitState(habitId: 'photo', lastWeekDone: 5),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Photograph every meal'), findsOneWidget);
    expect(
      find.text(
        'Last week you managed 5 days out of 7. '
        'You can keep this habit or take the next one.',
      ),
      findsOneWidget,
    );
    expect(find.text('Next: protein at every meal'), findsOneWidget);
    expect(find.text('Дальше: белок в каждом приёме пищи'), findsNothing);

    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: _lazyView(
          habit: const HabitState(habitId: 'walk', doneDays: {'2026-12-23'}),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Done today'), findsOneWidget);
    expect(find.text('Сегодня сделано'), findsNothing);

    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView(full: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Pick a habit for the week'), findsOneWidget);
    expect(find.text('Выберите привычку недели'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('habit block keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView()));
    await tester.pumpAndSettle();
    expect(find.text('Привычка недели'), findsOneWidget);
    expect(find.text('10 минут ходьбы после еды'), findsOneWidget);
    expect(
      find.text('Смягчает подъём сахара после еды и добавляет шаги.'),
      findsOneWidget,
    );
    expect(find.text('Сменить'), findsOneWidget);
    expect(find.text('Отметить сегодня'), findsOneWidget);
    for (final day in ['Пн', 'Вт', 'Ср', 'Чт', 'Пт', 'Сб', 'Вс']) {
      expect(find.text(day), findsOneWidget);
    }
    expect(find.text('Habit of the week'), findsNothing);
    expect(find.text('10-minute walk after a meal'), findsNothing);
    await tester.tap(find.text('Сменить'));
    await tester.pumpAndSettle();
    expect(find.text('Привычка на эту неделю'), findsOneWidget);
    expect(find.text('Взвешиваться утром'), findsOneWidget);
    expect(find.text('Habit for this week'), findsNothing);
    await tester.tap(find.text('Взвешиваться утром'));
    await tester.pumpAndSettle();

    await tester.pumpWidget(
      lazyApp(
        home: _lazyView(
          habit: const HabitState(habitId: 'photo', lastWeekDone: 5),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Фотографировать каждую еду'), findsOneWidget);
    expect(
      find.text(
        'На прошлой неделе получилось 5 дней из 7. '
        'Можно оставить эту привычку или взять следующую.',
      ),
      findsOneWidget,
    );
    expect(find.text('Дальше: белок в каждом приёме пищи'), findsOneWidget);
    expect(find.text('Next: protein at every meal'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('week summary speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView()),
    );
    await tester.pumpAndSettle();
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('weigh-ins'), findsOneWidget);
    expect(find.text('food photos'), findsOneWidget);
    expect(find.text('hunger check-ins'), findsOneWidget);
    expect(find.text('habit days'), findsOneWidget);
    expect(
      find.text(
        'This is data, not a grade: the more check-ins, '
        'the more accurate the hints.',
      ),
      findsOneWidget,
    );
    expect(find.text('Эта неделя'), findsNothing);
    expect(find.text('взвешивания'), findsNothing);
    expect(
      find.text(
        'Это данные, а не оценка: чем больше отметок, '
        'тем точнее подсказки.',
      ),
      findsNothing,
    );

    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: _lazyView(
          week: const WeekSummary(
            weighIns: 1,
            photos: 1,
            checkIns: 1,
            habitDays: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('weigh-in'), findsOneWidget);
    expect(find.text('food photo'), findsOneWidget);
    expect(find.text('hunger check-in'), findsOneWidget);
    expect(find.text('habit day'), findsOneWidget);

    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView(full: false)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text(
        'The week has just started. One small step is enough: '
        'a food photo or a weigh-in.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Неделя только началась. Хватит одного маленького шага: '
        'фото еды или взвешивания.',
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('week summary keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView()));
    await tester.pumpAndSettle();
    expect(find.text('Эта неделя'), findsOneWidget);
    expect(find.text('взвешивания'), findsOneWidget);
    expect(find.text('фото еды'), findsOneWidget);
    expect(find.text('отметки голода'), findsOneWidget);
    expect(find.text('дня привычки'), findsOneWidget);
    expect(
      find.text(
        'Это данные, а не оценка: чем больше отметок, '
        'тем точнее подсказки.',
      ),
      findsOneWidget,
    );
    expect(find.text('This week'), findsNothing);
    expect(find.text('weigh-ins'), findsNothing);
    expect(
      find.text(
        'This is data, not a grade: the more check-ins, '
        'the more accurate the hints.',
      ),
      findsNothing,
    );

    await tester.pumpWidget(
      lazyApp(
        home: _lazyView(
          week: const WeekSummary(
            weighIns: 1,
            photos: 1,
            checkIns: 1,
            habitDays: 1,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('взвешивание'), findsOneWidget);
    expect(find.text('фото еды'), findsOneWidget);
    expect(find.text('отметка голода'), findsOneWidget);
    expect(find.text('день привычки'), findsOneWidget);

    await tester.pumpWidget(
      lazyApp(
        home: _lazyView(
          week: const WeekSummary(
            weighIns: 5,
            photos: 5,
            checkIns: 5,
            habitDays: 5,
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('взвешиваний'), findsOneWidget);
    expect(find.text('отметок голода'), findsOneWidget);
    expect(find.text('дней привычки'), findsOneWidget);

    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    await tester.pumpAndSettle();
    expect(
      find.text(
        'Неделя только началась. Хватит одного маленького шага: '
        'фото еды или взвешивания.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'The week has just started. One small step is enough: '
        'a food photo or a weigh-in.',
      ),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('tool tile opens its screen', (tester) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    await tester.tap(find.text('Движение'));
    await tester.pumpAndSettle();
    expect(find.text('Напоминать размяться'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
  testWidgets('quick photo button is one tap away', (tester) async {
    var taps = 0;
    await tester.pumpWidget(
      lazyApp(home: _lazyView(onQuickPhoto: () => taps++)),
    );
    expect(find.text('Сегодня в фотодневнике: 2'), findsOneWidget);
    await tester.tap(find.text('Снять еду'));
    expect(taps, 1);
  });

  testWidgets('quick photo block speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Take a food photo'), findsOneWidget);
    expect(find.text('In the photo diary today: 2'), findsOneWidget);
    expect(find.text('Снять еду'), findsNothing);
    expect(find.text('Сегодня в фотодневнике: 2'), findsNothing);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView(full: false)),
    );
    await tester.pumpAndSettle();
    expect(
      find.text('One photo per meal. No counting needed.'),
      findsOneWidget,
    );
    expect(
      find.text('Одно фото на приём пищи. Считать ничего не нужно.'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('quick photo block keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView()));
    await tester.pumpAndSettle();
    expect(find.text('Снять еду'), findsOneWidget);
    expect(find.text('Сегодня в фотодневнике: 2'), findsOneWidget);
    expect(find.text('Take a food photo'), findsNothing);
    expect(find.text('In the photo diary today: 2'), findsNothing);
    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    await tester.pumpAndSettle();
    expect(
      find.text('Одно фото на приём пищи. Считать ничего не нужно.'),
      findsOneWidget,
    );
    expect(find.text('One photo per meal. No counting needed.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('weight can be logged from the trend card', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    await tester.pumpWidget(
      lazyApp(home: _lazyView(onLogWeight: () => taps++)),
    );
    expect(find.textContaining('До цели 82,0 кг осталось'), findsOneWidget);
    await tester.tap(find.text('Записать вес'));
    expect(taps, 1);
    expect(find.text('Изменить вес за сегодня'), findsNothing);
  });

  testWidgets('empty trend card still offers to log weight', (tester) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var taps = 0;
    await tester.pumpWidget(
      lazyApp(home: _lazyView(full: false, onLogWeight: () => taps++)),
    );
    await tester.tap(find.text('Записать вес'));
    expect(taps, 1);
  });

  testWidgets('trend and swaps blocks keep Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView()));
    await tester.pumpAndSettle();
    expect(find.text('Тренд веса'), findsOneWidget);
    expect(find.textContaining('Последнее взвешивание: '), findsOneWidget);
    expect(
      find.text('Скачки на весах — это вода и соль; ориентируйтесь на тренд.'),
      findsOneWidget,
    );
    expect(find.text('Где проще всего сэкономить'), findsOneWidget);
    expect(
      find.text(
        'Топ-3 источника калорий за 7 дней. Без запретов, только замены.',
      ),
      findsOneWidget,
    );
    expect(find.text('Апельсиновый сок — 1400 ккал/нед'), findsOneWidget);
    expect(
      find.text(
        'Целый фрукт вместо сока: та же сладость, меньше калорий и больше '
        'сытости.',
      ),
      findsOneWidget,
    );
    expect(find.text('Weight trend'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('trend and swaps blocks speak English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Weight trend'), findsOneWidget);
    expect(find.textContaining('Последнее взвешивание'), findsNothing);
    expect(
      find.textContaining('kg left to reach the goal of 82.0 kg.'),
      findsOneWidget,
    );
    expect(find.text('Log weight'), findsOneWidget);
    expect(
      find.text('Jumps on the scale are water and salt; follow the trend.'),
      findsOneWidget,
    );
    expect(find.text("Where it's easiest to save"), findsOneWidget);
    expect(
      find.text('Top 3 calorie sources over 7 days. No bans, only swaps.'),
      findsOneWidget,
    );
    expect(find.text('Апельсиновый сок — 1400 kcal/week'), findsOneWidget);
    expect(
      find.text(
        'A whole fruit instead of juice: the same sweetness, fewer calories '
        'and more fullness.',
      ),
      findsOneWidget,
    );
    expect(find.text('Где проще всего сэкономить'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('empty trend block speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView(full: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Weight trend'), findsOneWidget);
    expect(
      find.text(
        'Weigh yourself in the morning after the toilet, 3–7 times a week. '
        'Your smoothed trend will appear here after the first entry.',
      ),
      findsOneWidget,
    );
    expect(find.text('Log weight'), findsOneWidget);
    expect(find.text('Тренд веса'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a good week offers the next habit', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    String? picked;
    await tester.pumpWidget(
      lazyApp(
        home: _lazyView(
          habit: const HabitState(habitId: 'photo', lastWeekDone: 5),
          weighedToday: true,
          onPick: (id) => picked = id,
        ),
      ),
    );
    expect(find.text('Изменить вес за сегодня'), findsOneWidget);
    await tester.tap(find.textContaining('Дальше: белок'));
    expect(picked, 'protein');
  });

  testWidgets('evidence tile opens the explainer', (tester) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    await tester.tap(find.text('Как это устроено'));
    await tester.pumpAndSettle();
    expect(find.text('Чему верить больше'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('first steps guide a newcomer and vanish when done', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    var weighs = 0;
    var photos = 0;
    await tester.pumpWidget(
      lazyApp(
        home: _lazyView(
          full: false,
          onLogWeight: () => weighs++,
          onQuickPhoto: () => photos++,
        ),
      ),
    );
    expect(find.text('Первые шаги'), findsOneWidget);
    expect(find.text('0 из 3'), findsOneWidget);
    await tester.tap(find.text('Записать первый вес'));
    await tester.tap(find.text('Снять первую еду'));
    expect((weighs, photos), (1, 1));
    await tester.tap(find.text('Выбрать одну привычку'));
    await tester.pumpAndSettle();
    expect(find.text('Привычка на эту неделю'), findsOneWidget);

    await tester.pumpWidget(lazyApp(home: _lazyView()));
    await tester.pumpAndSettle();
    expect(find.text('Первые шаги'), findsNothing);
  });

  testWidgets('first steps card speaks English and fits narrow width', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        theme: ThemeData(useMaterial3: true),
        home: Scaffold(
          body: MediaQuery.withClampedTextScaling(
            minScaleFactor: 2.0,
            maxScaleFactor: 2.0,
            child: SingleChildScrollView(
              child: FirstStepsCard(
                steps: const FirstSteps(
                  weighed: false,
                  photographed: false,
                  habitPicked: false,
                ),
                onWeigh: () {},
                onPhoto: () {},
                onPickHabit: () {},
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('First steps'), findsOneWidget);
    expect(find.text('0 of 3'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('food myth card speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView(full: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Food is not the enemy'), findsOneWidget);
    expect(find.text('Myth of the day'), findsOneWidget);
    expect(find.text('All cards'), findsOneWidget);
    expect(find.text('Evidence level: A'), findsOneWidget);
    expect(
      find.text('Myth: Breakfast is required for weight loss'),
      findsOneWidget,
    );
    expect(find.textContaining('In an RCT meta-analysis'), findsOneWidget);
    expect(find.text('Еда не враг'), findsNothing);
    expect(find.text('Миф дня'), findsNothing);
    expect(find.text('Все карточки'), findsNothing);
    expect(find.text('Доказательность: A'), findsNothing);
    expect(find.text('Миф: Завтрак обязателен для похудения'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('food myth block keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    await tester.pumpAndSettle();
    expect(find.text('Еда не враг'), findsOneWidget);
    expect(find.text('Миф дня'), findsOneWidget);
    expect(find.text('Все карточки'), findsOneWidget);
    expect(find.text('Доказательность: A'), findsOneWidget);
    expect(find.text('Миф: Завтрак обязателен для похудения'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('useful block speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView(full: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Useful'), findsOneWidget);
    expect(find.text('Useful and enjoyable'), findsOneWidget);
    expect(find.text('Ready-made grocery product sets'), findsOneWidget);
    expect(find.text('How it works'), findsOneWidget);
    expect(find.text('Evidence-based nutrition without myths'), findsOneWidget);
    expect(find.text('Support'), findsOneWidget);
    expect(find.text('Support groups and self-check'), findsOneWidget);
    expect(find.text('Полезное'), findsNothing);
    expect(find.text('Полезно и приятно'), findsNothing);
    expect(find.text('Как это устроено'), findsNothing);
    expect(find.text('Поддержка'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('useful block keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    await tester.pumpAndSettle();
    expect(find.text('Полезное'), findsOneWidget);
    expect(find.text('Полезно и приятно'), findsOneWidget);
    expect(find.text('Готовые наборы продуктов из магазинов'), findsOneWidget);
    expect(find.text('Как это устроено'), findsOneWidget);
    expect(find.text('Доказательная диетология без мифов'), findsOneWidget);
    expect(find.text('Поддержка'), findsOneWidget);
    expect(find.text('Группы взаимопомощи и самопроверка'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tools block speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: _lazyView(full: false)),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tools'), findsOneWidget);
    expect(find.text('Photo diary'), findsOneWidget);
    expect(find.text('Meal photos without counting'), findsOneWidget);
    expect(find.text('Am I hungry?'), findsOneWidget);
    expect(find.text('Hunger or emotions'), findsOneWidget);
    expect(find.text('Measurements'), findsOneWidget);
    expect(find.text('Waist and reminder'), findsOneWidget);
    expect(find.text('Movement'), findsOneWidget);
    expect(find.text('Ideas and reminders'), findsOneWidget);
    expect(find.text('Plate and hand'), findsOneWidget);
    expect(find.text('Portions without counting'), findsOneWidget);
    expect(find.text('Tricky moments'), findsOneWidget);
    expect(find.text('If-then plans'), findsOneWidget);
    expect(find.text('Инструменты'), findsNothing);
    expect(find.text('Фотодневник'), findsNothing);
    expect(find.text('Я голоден?'), findsNothing);
    expect(find.text('Замеры'), findsNothing);
    expect(find.text('Движение'), findsNothing);
    expect(find.text('Тарелка и ладонь'), findsNothing);
    expect(find.text('Трудные моменты'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('tools block keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView(full: false)));
    await tester.pumpAndSettle();
    expect(find.text('Инструменты'), findsOneWidget);
    expect(find.text('Фотодневник'), findsOneWidget);
    expect(find.text('Фото еды без подсчёта'), findsOneWidget);
    expect(find.text('Я голоден?'), findsOneWidget);
    expect(find.text('Голод или эмоции'), findsOneWidget);
    expect(find.text('Замеры'), findsOneWidget);
    expect(find.text('Талия и напоминание'), findsOneWidget);
    expect(find.text('Движение'), findsOneWidget);
    expect(find.text('Идеи и напоминания'), findsOneWidget);
    expect(find.text('Тарелка и ладонь'), findsOneWidget);
    expect(find.text('Порции без подсчёта'), findsOneWidget);
    expect(find.text('Трудные моменты'), findsOneWidget);
    expect(find.text('Планы «если — то»'), findsOneWidget);
    expect(find.text('Tools'), findsNothing);
    expect(find.text('Photo diary'), findsNothing);
    expect(find.text('Am I hungry?'), findsNothing);
    expect(find.text('Movement'), findsNothing);
    expect(find.text('Tricky moments'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('support page speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const SupportPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Support'), findsOneWidget);
    expect(find.text('Mutual-aid groups (12 steps)'), findsOneWidget);
    expect(
      find.text('Free, anonymous, no diets or weight talk.'),
      findsOneWidget,
    );
    expect(find.text('Overeaters Anonymous Russia — online'), findsOneWidget);
    expect(find.text('Daily: Zoom, Telegram, GemSpace'), findsOneWidget);
    expect(
      find.text('Overeaters Anonymous Russia — in-person groups'),
      findsOneWidget,
    );
    expect(find.text('Meetings in cities'), findsOneWidget);
    expect(find.text('Moscow Intergroup OA'), findsOneWidget);
    expect(find.text('Online meeting schedule'), findsOneWidget);
    expect(find.text('ARPP'), findsOneWidget);
    expect(find.text('Anonymous support for eating disorders'), findsOneWidget);
    expect(find.text('Overeaters Anonymous'), findsOneWidget);
    expect(
      find.text('International community, Russian version'),
      findsOneWidget,
    );
    expect(find.text('Checking your relationship with food'), findsOneWidget);
    expect(
      find.text(
        'Five SCOFF questions. This is not a diagnosis, but a reason to talk to a specialist.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Do you make yourself vomit because you feel uncomfortably full?',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Do you worry that you have lost control over how much you eat?',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Have you recently lost more than 6 kg in 3 months?'),
      findsOneWidget,
    );
    expect(
      find.text('Do you believe you are fat when others say you are too thin?'),
      findsOneWidget,
    );
    expect(
      find.text('Would you say that food dominates your life?'),
      findsOneWidget,
    );
    expect(find.text('Поддержка'), findsNothing);
    expect(find.text('Группы взаимопомощи (12 шагов)'), findsNothing);
    expect(find.text('Проверка отношений с едой'), findsNothing);
    expect(find.textContaining('Два и более ответа'), findsNothing);

    final warning = find.textContaining("Two or more 'yes' answers");
    expect(warning, findsNothing);
    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pump();
    expect(warning, findsNothing);
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    expect(warning, findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('support page keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const SupportPage()));
    await tester.pumpAndSettle();
    expect(find.text('Поддержка'), findsOneWidget);
    expect(find.text('Группы взаимопомощи (12 шагов)'), findsOneWidget);
    expect(
      find.text('Бесплатно, анонимно, без диет и обсуждения веса.'),
      findsOneWidget,
    );
    expect(find.text('Анонимные Переедающие России — онлайн'), findsOneWidget);
    expect(find.text('Ежедневно: Zoom, Telegram, GemSpace'), findsOneWidget);
    expect(
      find.text('Анонимные Переедающие России — очные группы'),
      findsOneWidget,
    );
    expect(find.text('Встречи в городах'), findsOneWidget);
    expect(find.text('Московская интергруппа АП'), findsOneWidget);
    expect(find.text('Расписание онлайн-собраний'), findsOneWidget);
    expect(find.text('АРПП'), findsOneWidget);
    expect(
      find.text('Анонимные с расстройством пищевого поведения'),
      findsOneWidget,
    );
    expect(find.text('Overeaters Anonymous'), findsOneWidget);
    expect(
      find.text('Международное сообщество, русская версия'),
      findsOneWidget,
    );
    expect(find.text('Проверка отношений с едой'), findsOneWidget);
    expect(
      find.text(
        'Пять вопросов SCOFF. Это не диагноз, а повод поговорить со специалистом.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Вызываете ли вы рвоту, потому что чувствуете неприятную переполненность?',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Беспокоитесь ли вы, что потеряли контроль над количеством съеденного?',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Похудели ли вы недавно более чем на 6 кг за 3 месяца?'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Считаете ли вы себя полным, когда другие говорят, что вы слишком худой?',
      ),
      findsOneWidget,
    );
    expect(
      find.text('Можно ли сказать, что еда доминирует в вашей жизни?'),
      findsOneWidget,
    );
    expect(find.textContaining('Two or more'), findsNothing);

    await tester.tap(find.byType(CheckboxListTile).at(0));
    await tester.pump();
    await tester.tap(find.byType(CheckboxListTile).at(1));
    await tester.pump();
    expect(
      find.text(
        'Два и более ответа «да» — признак возможного расстройства пищевого поведения. '
        'Пожалуйста, не урезайте калории самостоятельно: обратитесь к психотерапевту '
        'или психиатру, работающему с РПП, и посетите одну из групп выше. '
        'Подсчёт калорий в такой ситуации может навредить.',
      ),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('measurements page speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const MeasurementsPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Measurements'), findsOneWidget);
    expect(find.text('Remind me to weigh in'), findsOneWidget);
    expect(find.text('Quiet morning notification'), findsOneWidget);
    expect(find.text('Waist circumference'), findsOneWidget);
    expect(find.text('Log waist'), findsOneWidget);
    expect(
      find.textContaining('Sometimes weight stays the same'),
      findsOneWidget,
    );
    expect(find.textContaining('How to measure:'), findsOneWidget);
    expect(find.textContaining('NICE guideline NG246'), findsOneWidget);
    expect(find.text('Замеры'), findsNothing);
    expect(find.text('Напоминать взвеситься'), findsNothing);
    expect(find.text('Тихое уведомление утром'), findsNothing);
    expect(find.text('Обхват талии'), findsNothing);
    expect(find.text('Записать талию'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('measurements page keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const MeasurementsPage()));
    await tester.pumpAndSettle();
    expect(find.text('Замеры'), findsOneWidget);
    expect(find.text('Напоминать взвеситься'), findsOneWidget);
    expect(find.text('Тихое уведомление утром'), findsOneWidget);
    expect(find.text('Обхват талии'), findsOneWidget);
    expect(find.text('Записать талию'), findsOneWidget);
    expect(
      find.textContaining('Бывает, что вес стоит, а талия уменьшается'),
      findsOneWidget,
    );
    expect(find.textContaining('Как мерить:'), findsOneWidget);
    expect(
      find.textContaining('Оценка по руководству NICE NG246'),
      findsOneWidget,
    );
    expect(find.text('Measurements'), findsNothing);
    expect(find.text('Remind me to weigh in'), findsNothing);
    expect(find.text('Waist circumference'), findsNothing);
    expect(find.text('Log waist'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('portion guide speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const PortionGuidePage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Plate and hand'), findsOneWidget);
    expect(
      find.text(
        'A way to build a portion without scales or counting: '
        'divide a plate about 23 cm across into three parts.',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label ==
                'Plate diagram: half vegetables, a quarter protein, '
                    'a quarter side dish',
      ),
      findsOneWidget,
    );
    expect(find.text('Vegetables — half'), findsOneWidget);
    expect(find.text('Protein — quarter'), findsOneWidget);
    expect(find.text('Side dish — quarter'), findsOneWidget);
    expect(
      find.text(
        'Cucumbers, tomatoes, cabbage, carrots, zucchini, greens, mushrooms. '
        'Fresh, stewed, pickled, or frozen — any kind.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Chicken, fish, eggs, cottage cheese, lean meat, tofu. '
        'A portion about the size of your palm without the fingers.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Buckwheat, rice, pasta, potatoes, legumes, bread, fruit. '
        'A portion about the size of your fist.',
      ),
      findsOneWidget,
    );
    expect(find.text('Hand measures'), findsOneWidget);
    expect(
      find.text(
        'When there is no plate: at a party, in a cafeteria, '
        'or with a food container.',
      ),
      findsOneWidget,
    );
    expect(find.text('Palm'), findsOneWidget);
    expect(find.text('meat, fish, poultry'), findsOneWidget);
    expect(find.text('Fist'), findsOneWidget);
    expect(find.text('grains, pasta, potatoes'), findsOneWidget);
    expect(find.text('Two handfuls'), findsOneWidget);
    expect(find.text('vegetables and greens'), findsOneWidget);
    expect(find.text('Thumb'), findsOneWidget);
    expect(find.text('oil, nuts, cheese'), findsOneWidget);
    expect(find.text('What it looks like'), findsOneWidget);
    expect(find.text('A regular dinner'), findsOneWidget);
    expect(
      find.text(
        'A fist-sized portion of buckwheat, a skinless chicken thigh, '
        'and half a plate of cabbage salad.',
      ),
      findsOneWidget,
    );
    expect(find.text('When you don\'t feel like cooking'), findsOneWidget);
    expect(
      find.text(
        'Dumplings on a quarter of the plate, plus an egg or cottage cheese '
        'and frozen vegetables from the microwave.',
      ),
      findsOneWidget,
    );
    expect(find.text('Soup counts too'), findsOneWidget);
    expect(
      find.text(
        'Vegetable soup or borscht fills the vegetable half. '
        'Add a piece of meat and a slice of bread.',
      ),
      findsOneWidget,
    );
    expect(find.text('Room for dessert'), findsOneWidget);
    expect(
      find.text(
        'Dessert can take the place of the side dish instead of being '
        'added on top. There is no need to ban it.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'The plate diagram comes from the “Diabetes Plate” method',
      ),
      findsOneWidget,
    );
    expect(find.text('Primary source (in English)'), findsOneWidget);
    expect(find.text('Тарелка и ладонь'), findsNothing);
    expect(find.text('Мерка рукой'), findsNothing);
    expect(find.text('Обычный ужин'), findsNothing);
    expect(find.text('Первоисточник (на английском)'), findsNothing);
    expect(
      find.textContaining('Схема тарелки — «Diabetes Plate»'),
      findsNothing,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('portion guide keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const PortionGuidePage()));
    await tester.pumpAndSettle();
    expect(find.text('Тарелка и ладонь'), findsOneWidget);
    expect(
      find.text(
        'Способ собрать порцию без весов и подсчёта: делим тарелку '
        'диаметром около 23 см на три части.',
      ),
      findsOneWidget,
    );
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Semantics &&
            w.properties.label ==
                'Схема тарелки: половина — овощи, четверть — белок, '
                    'четверть — гарнир',
      ),
      findsOneWidget,
    );
    expect(find.text('Овощи — половина'), findsOneWidget);
    expect(find.text('Белок — четверть'), findsOneWidget);
    expect(find.text('Гарнир — четверть'), findsOneWidget);
    expect(
      find.text(
        'Огурцы, помидоры, капуста, морковь, кабачки, зелень, грибы. '
        'Свежие, тушёные, квашеные, замороженные — любые.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Курица, рыба, яйца, творог, нежирное мясо, тофу. '
        'Порция примерно с ладонь без пальцев.',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Гречка, рис, макароны, картофель, бобовые, хлеб, фрукты. '
        'Порция примерно с кулак.',
      ),
      findsOneWidget,
    );
    expect(find.text('Мерка рукой'), findsOneWidget);
    expect(
      find.text('Когда тарелки нет: в гостях, в столовой, с контейнером.'),
      findsOneWidget,
    );
    expect(find.text('Ладонь'), findsOneWidget);
    expect(find.text('мясо, рыба, птица'), findsOneWidget);
    expect(find.text('Кулак'), findsOneWidget);
    expect(find.text('крупа, макароны, картофель'), findsOneWidget);
    expect(find.text('Две горсти'), findsOneWidget);
    expect(find.text('овощи и зелень'), findsOneWidget);
    expect(find.text('Большой палец'), findsOneWidget);
    expect(find.text('масло, орехи, сыр'), findsOneWidget);
    expect(find.text('Как это выглядит'), findsOneWidget);
    expect(find.text('Обычный ужин'), findsOneWidget);
    expect(
      find.text(
        'Гречка с кулак, куриное бедро без кожи, '
        'полтарелки салата из капусты.',
      ),
      findsOneWidget,
    );
    expect(find.text('Когда лень готовить'), findsOneWidget);
    expect(
      find.text(
        'Пельмени на четверть тарелки, к ним яйцо или творог '
        'и замороженные овощи из микроволновки.',
      ),
      findsOneWidget,
    );
    expect(find.text('Суп тоже считается'), findsOneWidget);
    expect(
      find.text(
        'Овощной суп или борщ закрывают овощную половину. '
        'К нему — кусок мяса и ломтик хлеба.',
      ),
      findsOneWidget,
    );
    expect(find.text('Место для сладкого'), findsOneWidget);
    expect(
      find.text(
        'Десерт удобно положить на место гарнира, а не «сверх». '
        'Запрещать его не нужно.',
      ),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Схема тарелки — «Diabetes Plate» Американской диабетической',
      ),
      findsOneWidget,
    );
    expect(find.text('Первоисточник (на английском)'), findsOneWidget);
    expect(find.text('Plate and hand'), findsNothing);
    expect(find.text('Hand measures'), findsNothing);
    expect(find.text('A regular dinner'), findsNothing);
    expect(find.text('Primary source (in English)'), findsNothing);
    expect(find.textContaining('The plate diagram comes from'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('evidence page speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const EvidencePage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('How it works'), findsOneWidget);
    expect(
      find.text(
        'Evidence-based nutrition does not divide food into good and bad. '
        'It asks what exactly was tested, in whom, and how large the effect '
        'is.',
      ),
      findsOneWidget,
    );
    expect(find.text('What to trust more'), findsOneWidget);
    expect(find.text('Systematic reviews and meta-analyses'), findsOneWidget);
    expect(
      find.text('Gather all studies on a question and assess their quality.'),
      findsOneWidget,
    );
    expect(find.text('Randomized trials (RCTs)'), findsOneWidget);
    expect(
      find.text(
        'People are randomly split into groups — that lets us talk about '
        'cause.',
      ),
      findsOneWidget,
    );
    expect(find.text('Cohort studies'), findsOneWidget);
    expect(
      find.text('People are followed for years. You see a link, not a cause.'),
      findsOneWidget,
    );
    expect(find.text('Case-control and case series'), findsOneWidget);
    expect(
      find.text('Good for hypotheses, not for conclusions.'),
      findsOneWidget,
    );
    expect(find.text('Opinions, mechanisms, mice and cells'), findsOneWidget);
    expect(
      find.text('Where most sensational headlines come from.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'This is a starting point, not a verdict. Under GRADE, RCT evidence',
      ),
      findsOneWidget,
    );
    expect(find.text('What affects weight'), findsOneWidget);
    expect(
      find.textContaining(
        'From the largest contribution to the smallest. The order is a '
        'practical summary of the research',
      ),
      findsOneWidget,
    );
    expect(find.text('Energy balance'), findsOneWidget);
    expect(
      find.textContaining(
        'Weight goes down when, over weeks, you eat less than you spend.',
      ),
      findsOneWidget,
    );
    expect(find.text('Adherence'), findsOneWidget);
    expect(
      find.textContaining(
        'In the year-long DIETFITS trial (609 people), low-fat and '
        'low-carb diets gave comparable results.',
      ),
      findsOneWidget,
    );
    expect(find.text('Protein'), findsOneWidget);
    expect(
      find.textContaining(
        'Reviews of RCTs converge on 1.2–1.6 g per kg of body weight per day',
      ),
      findsOneWidget,
    );
    expect(find.text('Processing level and food volume'), findsOneWidget);
    expect(
      find.text(
        "In Hall's trial (20 people, 2 weeks each), people ate about "
        '500 kcal more per day on an ultra-processed diet, even though the '
        'meals were matched for calories, sugar, fat, and fiber.',
      ),
      findsOneWidget,
    );
    expect(find.text('Sleep and movement'), findsOneWidget);
    expect(
      find.textContaining(
        'Too little sleep increases appetite. Activity speeds up weight loss '
        'only slightly',
      ),
      findsOneWidget,
    );
    expect(find.text('Meal timing and supplements'), findsOneWidget);
    expect(
      find.textContaining(
        'Intermittent fasting works no better than an ordinary deficit at '
        'equal calories. The contribution of “fat burners” is small or '
        'unproven.',
      ),
      findsOneWidget,
    );
    expect(find.text('A safe pace'), findsOneWidget);
    expect(
      find.text(
        'The UK NICE guideline calls losing 0.5–1 kg per week safe and '
        'sustainable, and a realistic first goal is minus 5–10% of your '
        "starting weight. Anything faster only under a doctor's supervision.",
      ),
      findsOneWidget,
    );
    expect(find.text('Six questions for any food headline'), findsOneWidget);
    expect(
      find.text('Who was tested: people, mice, or cells in a dish?'),
      findsOneWidget,
    );
    expect(
      find.text('Was there a control group and random assignment?'),
      findsOneWidget,
    );
    expect(
      find.text(
        'How many participants were there, and how long did the study run?',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'What was measured: weight and health, or a single lab marker?',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'How large is the effect — not just “statistically significant”?',
      ),
      findsOneWidget,
    );
    expect(
      find.text(
        'Have other groups replicated the result, and who paid for the work?',
      ),
      findsOneWidget,
    );
    expect(find.text('Sources'), findsOneWidget);
    expect(
      find.text('Cochrane: how evidence certainty is assessed (GRADE)'),
      findsOneWidget,
    );
    expect(
      find.text('Handbook for review authors, chapter 14'),
      findsOneWidget,
    );
    expect(
      find.text('DIETFITS: low-fat and low-carbohydrate diets'),
      findsOneWidget,
    );
    expect(find.text('Gardner et al., JAMA, 2018'), findsOneWidget);
    expect(
      find.text('Ultra-processed food and calorie intake'),
      findsOneWidget,
    );
    expect(find.text('Hall et al., Cell Metabolism, 2019'), findsOneWidget);
    expect(
      find.text('The role of protein in weight loss and maintenance'),
      findsOneWidget,
    );
    expect(
      find.text('Leidy et al., American Journal of Clinical Nutrition, 2015'),
      findsOneWidget,
    );
    expect(
      find.text('NICE: overweight and obesity management'),
      findsOneWidget,
    );
    expect(find.text('Clinical guideline NG246'), findsOneWidget);
    expect(
      find.text('Diets for weight loss: comparing approaches'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Position stand of the International Society of Sports Nutrition '
        '(ISSN)',
      ),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'This is reference information, not medical advice. With chronic '
        'conditions, during pregnancy, or with eating disorders',
      ),
      findsOneWidget,
    );
    expect(find.text('Как это устроено'), findsNothing);
    expect(find.text('Чему верить больше'), findsNothing);
    expect(find.text('Что влияет на вес'), findsNothing);
    expect(find.text('Безопасный темп'), findsNothing);
    expect(find.text('Первоисточники'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('evidence page keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 4000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const EvidencePage()));
    await tester.pumpAndSettle();
    expect(find.text('Как это устроено'), findsOneWidget);
    expect(
      find.text(
        'Доказательная диетология не делит еду на хорошую и плохую. '
        'Она спрашивает: что именно проверяли, на ком и насколько велик '
        'эффект.',
      ),
      findsOneWidget,
    );
    expect(find.text('Чему верить больше'), findsOneWidget);
    expect(find.text('Систематические обзоры и метаанализы'), findsOneWidget);
    expect(
      find.text(
        'Собирают все исследования по вопросу и оценивают их качество.',
      ),
      findsOneWidget,
    );
    expect(find.text('Рандомизированные исследования (РКИ)'), findsOneWidget);
    expect(
      find.text(
        'Людей случайно делят на группы — так можно говорить о причине.',
      ),
      findsOneWidget,
    );
    expect(find.text('Когортные наблюдения'), findsOneWidget);
    expect(
      find.text('Годами следят за людьми. Видна связь, но не причина.'),
      findsOneWidget,
    );
    expect(find.text('Случай-контроль, серии случаев'), findsOneWidget);
    expect(find.text('Годятся для гипотез, а не для выводов.'), findsOneWidget);
    expect(find.text('Мнения, механизмы, мыши и клетки'), findsOneWidget);
    expect(
      find.text('Отсюда берётся большинство громких заголовков.'),
      findsOneWidget,
    );
    expect(
      find.textContaining(
        'Это отправная точка, а не приговор. По системе GRADE данные РКИ',
      ),
      findsOneWidget,
    );
    expect(find.text('Что влияет на вес'), findsOneWidget);
    expect(
      find.textContaining(
        'От большего вклада к меньшему. Порядок — практическое обобщение '
        'исследований',
      ),
      findsOneWidget,
    );
    expect(find.text('Баланс энергии'), findsOneWidget);
    expect(
      find.textContaining(
        'Вес снижается, когда за недели съедено меньше, чем потрачено.',
      ),
      findsOneWidget,
    );
    expect(find.text('Соблюдаемость'), findsOneWidget);
    expect(
      find.textContaining(
        'В годовом РКИ DIETFITS (609 человек) низкожировая и '
        'низкоуглеводная диеты дали сопоставимый результат.',
      ),
      findsOneWidget,
    );
    expect(find.text('Белок'), findsOneWidget);
    expect(
      find.textContaining(
        'Обзоры РКИ сходятся на 1,2–1,6 г на кг массы тела в день',
      ),
      findsOneWidget,
    );
    expect(find.text('Степень обработки и объём еды'), findsOneWidget);
    expect(
      find.textContaining(
        'В РКИ Холла (20 человек, по 2 недели) на ультраобработанном '
        'рационе ели примерно на 500 ккал в день больше',
      ),
      findsOneWidget,
    );
    expect(find.text('Сон и движение'), findsOneWidget);
    expect(
      find.textContaining(
        'Недосып усиливает аппетит. Активность слабо ускоряет снижение',
      ),
      findsOneWidget,
    );
    expect(find.text('Время еды и добавки'), findsOneWidget);
    expect(
      find.textContaining(
        'Интервальное голодание работает не лучше обычного дефицита при '
        'равных калориях. Вклад «жиросжигателей» мал или не доказан.',
      ),
      findsOneWidget,
    );
    expect(find.text('Безопасный темп'), findsOneWidget);
    expect(
      find.text(
        'Британское руководство NICE называет безопасным и устойчивым '
        'снижение на 0,5–1 кг в неделю, а реалистичной первой целью — '
        'минус 5–10 % исходного веса. Быстрее — только под наблюдением врача.',
      ),
      findsOneWidget,
    );
    expect(find.text('Шесть вопросов к любой новости о еде'), findsOneWidget);
    expect(
      find.text('На ком проверяли: на людях, на мышах или в пробирке?'),
      findsOneWidget,
    );
    expect(
      find.text('Была ли контрольная группа и случайное распределение?'),
      findsOneWidget,
    );
    expect(
      find.text('Сколько было участников и как долго шло исследование?'),
      findsOneWidget,
    );
    expect(
      find.text('Что измеряли: вес и здоровье или один показатель в анализах?'),
      findsOneWidget,
    );
    expect(
      find.text('Насколько велик эффект, а не только «статистически значим»?'),
      findsOneWidget,
    );
    expect(
      find.text('Повторили ли результат другие группы и кто оплатил работу?'),
      findsOneWidget,
    );
    expect(find.text('Первоисточники'), findsOneWidget);
    expect(
      find.text('Cochrane: как оценивают надёжность данных (GRADE)'),
      findsOneWidget,
    );
    expect(
      find.text('Руководство для авторов обзоров, глава 14'),
      findsOneWidget,
    );
    expect(
      find.text('DIETFITS: низкожировая и низкоуглеводная диеты'),
      findsOneWidget,
    );
    expect(find.text('Gardner и др., JAMA, 2018'), findsOneWidget);
    expect(
      find.text('Ультраобработанная еда и калорийность рациона'),
      findsOneWidget,
    );
    expect(find.text('Hall и др., Cell Metabolism, 2019'), findsOneWidget);
    expect(find.text('Роль белка в снижении и удержании веса'), findsOneWidget);
    expect(
      find.text('Leidy и др., American Journal of Clinical Nutrition, 2015'),
      findsOneWidget,
    );
    expect(
      find.text('NICE: ведение избыточного веса и ожирения'),
      findsOneWidget,
    );
    expect(find.text('Клиническое руководство NG246'), findsOneWidget);
    expect(
      find.text('Диеты для снижения веса: сравнение подходов'),
      findsOneWidget,
    );
    expect(
      find.text('Позиция Международного общества спортивного питания (ISSN)'),
      findsOneWidget,
    );
    await tester.drag(find.byType(ListView), const Offset(0, -4000));
    await tester.pumpAndSettle();
    expect(
      find.textContaining(
        'Это справочная информация, а не медицинская рекомендация. При '
        'хронических заболеваниях, беременности и расстройствах пищевого '
        'поведения план питания обсуждают с врачом.',
      ),
      findsOneWidget,
    );
    expect(find.text('How it works'), findsNothing);
    expect(find.text('What to trust more'), findsNothing);
    expect(find.text('What affects weight'), findsNothing);
    expect(find.text('A safe pace'), findsNothing);
    expect(find.text('Sources'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('evidence sources keep their links in both locales', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));
    final ruLinks = [for (final source in evidenceSources(ru)) source.url];
    final enLinks = [for (final source in evidenceSources(en)) source.url];
    expect(ruLinks, enLinks);
    expect(ruLinks, hasLength(6));
    expect(ruLinks.every((url) => url.startsWith('https://')), isTrue);
    expect(evidenceLadder(en), hasLength(5));
    expect(evidencePriorities(en), hasLength(6));
    expect(evidenceQuestions(en), hasLength(6));
    expect(evidenceQuestions(ru), hasLength(6));
  });

  testWidgets('reference list opens its screens', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: _lazyView()));
    await tester.tap(find.text('Тарелка и ладонь'));
    await tester.pumpAndSettle();
    expect(find.text('Мерка рукой'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('adaptive goal card opens the review', (tester) async {
    var opened = false;
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(home: _lazyView(onOpenAdaptiveGoal: () => opened = true)),
    );
    final card = find.bySemanticsIdentifier('lazy-adaptive-goal');
    await tester.ensureVisible(card);
    await tester.tap(card);
    await tester.pump();
    expect(opened, isTrue);
    expect(find.text('Ваш расход по факту'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('movement page speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const MicroActivitiesPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Easy movement'), findsOneWidget);
    expect(find.text('Remind me to move'), findsOneWidget);
    expect(
      find.text('A quiet notification with a 1–2 minute idea'),
      findsOneWidget,
    );
    expect(
      find.textContaining('Everyday activity (NEAT) differs'),
      findsOneWidget,
    );
    expect(find.text('Stand up and walk for 2 minutes'), findsOneWidget);
    expect(find.text('Audiobooks only while walking'), findsOneWidget);
    expect(find.text('Движение без усилий'), findsNothing);
    expect(find.text('Напоминать размяться'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('movement page keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 3200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const MicroActivitiesPage()));
    await tester.pumpAndSettle();
    expect(find.text('Движение без усилий'), findsOneWidget);
    expect(find.text('Напоминать размяться'), findsOneWidget);
    expect(
      find.text('Тихое уведомление с идеей на 1–2 минуты'),
      findsOneWidget,
    );
    expect(find.textContaining('Бытовая активность (NEAT)'), findsOneWidget);
    expect(find.text('Встать и пройтись 2 минуты'), findsOneWidget);
    expect(find.text('Аудиокнига только на ходу'), findsOneWidget);
    expect(find.text('Easy movement'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('movement activities are localized in both locales', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));
    final ruList = microActivities(ru);
    final enList = microActivities(en);
    expect(ruList, hasLength(10));
    expect(enList, hasLength(10));
    for (var i = 0; i < enList.length; i++) {
      expect(enList[i].title, isNotEmpty);
      expect(enList[i].how, isNotEmpty);
      expect(enList[i].where, isNotEmpty);
      expect(ruList[i].title, isNot(enList[i].title));
      expect(ruList[i].how, isNot(enList[i].how));
      expect(ruList[i].where, isNot(enList[i].where));
      expect(RegExp(r'[А-Яа-яЁё]').hasMatch(enList[i].title), isFalse);
    }
  });

  testWidgets('if-then plans speak English', (tester) async {
    tester.view.physicalSize = const Size(411, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const IfThenPlansPage(initialOwn: ['evening']),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Tricky moments'), findsOneWidget);
    expect(find.text('My plans'), findsOneWidget);
    expect(find.text('Other situations'), findsOneWidget);
    expect(
      find.text('You crave something sweet in the evening'),
      findsOneWidget,
    );
    expect(
      find.text(
        'Then have yogurt or fruit first, and sweets after if you still '
        'want them.',
      ),
      findsOneWidget,
    );
    expect(find.text('No energy to cook'), findsOneWidget);
    expect(
      find.textContaining('In a meta-analysis of 23 studies'),
      findsOneWidget,
    );
    expect(find.text('Adriaanse et al., Appetite, 2011'), findsOneWidget);
    expect(find.text('Трудные моменты'), findsNothing);
    expect(find.text('Мои планы'), findsNothing);
    expect(find.text('Вчера я переел'), findsNothing);
    expect(find.bySemanticsIdentifier('plans-card-evening'), findsOneWidget);
    expect(find.bySemanticsIdentifier('plans-source'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('if-then plans keep Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 5000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(home: const IfThenPlansPage(initialOwn: ['evening'])),
    );
    await tester.pumpAndSettle();
    expect(find.text('Трудные моменты'), findsOneWidget);
    expect(
      find.textContaining('Решение, принятое заранее, не требует силы воли'),
      findsOneWidget,
    );
    expect(find.text('Мои планы'), findsOneWidget);
    expect(find.text('Другие ситуации'), findsOneWidget);
    expect(find.text('Вечером тянет на сладкое'), findsOneWidget);
    expect(
      find.text(
        'То сначала съем йогурт или фрукт, а сладкое — после, если всё ещё '
        'хочется.',
      ),
      findsOneWidget,
    );
    expect(find.text('Нет сил готовить'), findsOneWidget);
    expect(
      find.textContaining('В метаанализе 23 исследований'),
      findsOneWidget,
    );
    expect(find.text('Adriaanse и др., Appetite, 2011'), findsOneWidget);
    expect(find.text('Tricky moments'), findsNothing);
    expect(find.text('My plans'), findsNothing);
    expect(find.text('Other situations'), findsNothing);
    expect(find.text('No energy to cook'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('if-then plans are localized in both locales', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));
    final ruPlans = ifThenPlans(ru);
    final enPlans = ifThenPlans(en);
    expect(ruPlans, hasLength(10));
    expect(enPlans, hasLength(10));
    final cyrillic = RegExp(r'[А-Яа-яЁё]');
    for (var i = 0; i < enPlans.length; i++) {
      expect(ruPlans[i].id, enPlans[i].id);
      expect(enPlans[i].situation, isNotEmpty);
      expect(enPlans[i].action, isNotEmpty);
      expect(enPlans[i].why, isNotEmpty);
      expect(ruPlans[i].situation, isNot(enPlans[i].situation));
      expect(ruPlans[i].action, isNot(enPlans[i].action));
      expect(ruPlans[i].why, isNot(enPlans[i].why));
      expect(cyrillic.hasMatch(enPlans[i].situation), isFalse);
      expect(cyrillic.hasMatch(enPlans[i].action), isFalse);
      expect(cyrillic.hasMatch(enPlans[i].why), isFalse);
      expect(planSentence(ru, ruPlans[i]), startsWith('Если '));
      expect(planSentence(en, enPlans[i]), startsWith('If '));
      expect(planSentence(en, enPlans[i]), endsWith('.'));
    }
  });

  test('photos are counted per calendar day', () {
    final times = [
      DateTime(2026, 12, 23, 8),
      DateTime(2026, 12, 23, 23, 59),
      DateTime(2026, 12, 24, 0, 1),
    ];
    expect(countOnDay(times, DateTime(2026, 12, 23, 12)), 2);
    expect(countOnDay(times, DateTime(2026, 12, 25)), 0);
  });

  testWidgets('hunger check-in speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const HungerCheckInPage()),
    );
    await tester.pumpAndSettle();
    expect(find.text('Am I hungry?'), findsOneWidget);
    expect(find.text('How hungry are you: 5 out of 10'), findsOneWidget);
    expect(
      find.text(
        'Moderate hunger is a good time to eat. Start with protein and '
        'vegetables.',
      ),
      findsOneWidget,
    );
    expect(find.text('What is prompting you to eat?'), findsOneWidget);
    for (final label in [
      'Hunger',
      'Scheduled mealtime',
      'Boredom',
      'Stress',
      'Tiredness',
      'Company',
      'Looks tasty',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Log it'), findsOneWidget);
    expect(find.text('Голод'), findsNothing);
    expect(find.text('Отметить'), findsNothing);
    expect(find.bySemanticsIdentifier('hunger-slider'), findsOneWidget);
    expect(find.bySemanticsIdentifier('hunger-reason-hungry'), findsOneWidget);
    expect(find.bySemanticsIdentifier('hunger-reason-tasty'), findsOneWidget);
    expect(find.bySemanticsIdentifier('hunger-submit'), findsOneWidget);
    final submit = tester.getSize(find.bySemanticsIdentifier('hunger-submit'));
    expect(submit.height, greaterThanOrEqualTo(48));
    expect(submit.width, greaterThanOrEqualTo(48));
    final chip = tester.getSize(
      find.bySemanticsIdentifier('hunger-reason-bored'),
    );
    expect(chip.height, greaterThanOrEqualTo(48));
    expect(chip.width, greaterThanOrEqualTo(48));
    final slider = tester.getSize(find.bySemanticsIdentifier('hunger-slider'));
    expect(slider.height, greaterThanOrEqualTo(48));
    // A chosen reason stays selected when the chips carry English labels.
    await tester.tap(find.bySemanticsIdentifier('hunger-reason-bored'));
    await tester.pump();
    final bored = tester.widget<ChoiceChip>(find.byType(ChoiceChip).at(2));
    expect(bored.selected, isTrue);
    // Low hunger offers the pause, in English.
    await tester.drag(find.byType(Slider), const Offset(-600, 0));
    await tester.pump();
    expect(
      find.textContaining('Your body doesn\'t seem hungry'),
      findsOneWidget,
    );
    expect(find.text('Pause for 10 minutes'), findsOneWidget);
    expect(find.bySemanticsIdentifier('hunger-pause-start'), findsOneWidget);
    final pause = tester.getSize(
      find.bySemanticsIdentifier('hunger-pause-start'),
    );
    expect(pause.height, greaterThanOrEqualTo(48));
    await tester.tap(find.bySemanticsIdentifier('hunger-pause-start'));
    await tester.pump();
    expect(find.text('10:00'), findsOneWidget);
    expect(find.text('Pause'), findsOneWidget);
    expect(find.bySemanticsIdentifier('hunger-pause-stop'), findsOneWidget);
    final stop = tester.getSize(
      find.bySemanticsIdentifier('hunger-pause-stop'),
    );
    expect(stop.height, greaterThanOrEqualTo(48));
    expect(stop.width, greaterThanOrEqualTo(48));
    await tester.tap(find.bySemanticsIdentifier('hunger-pause-stop'));
    await tester.pump();
    expect(find.text('Pause for 10 minutes'), findsOneWidget);
    expect(find.text('Пауза 10 минут'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('hunger check-in keeps Russian labels', (tester) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(lazyApp(home: const HungerCheckInPage()));
    await tester.pumpAndSettle();
    expect(find.text('Я голоден?'), findsOneWidget);
    expect(find.text('Насколько вы голодны: 5 из 10'), findsOneWidget);
    expect(
      find.text(
        'Умеренный голод — хорошее время поесть. Начните с белка и овощей.',
      ),
      findsOneWidget,
    );
    expect(find.text('Что подталкивает поесть?'), findsOneWidget);
    expect(find.text('Голод'), findsOneWidget);
    expect(find.text('Время по расписанию'), findsOneWidget);
    expect(find.text('Вкусно выглядит'), findsOneWidget);
    expect(find.text('Отметить'), findsOneWidget);
    await tester.drag(find.byType(Slider), const Offset(-600, 0));
    await tester.pump();
    expect(find.text('Пауза 10 минут'), findsOneWidget);
    expect(find.textContaining('Похоже, тело не голодно'), findsOneWidget);
    expect(find.text('Am I hungry?'), findsNothing);
    expect(find.text('Log it'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  test('hunger reasons are localized in both locales', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));
    final cyrillic = RegExp(r'[А-Яа-яЁё]');
    expect(checkInReasonIds, hasLength(7));
    for (final id in checkInReasonIds) {
      final ruLabel = checkInReasonLabel(ru, id);
      final enLabel = checkInReasonLabel(en, id);
      expect(ruLabel, isNotEmpty);
      expect(enLabel, isNotEmpty);
      expect(ruLabel, isNot(enLabel));
      expect(cyrillic.hasMatch(enLabel), isFalse);
      expect(checkInReasonLabel(ru, ruLabel), ruLabel);
      expect(checkInReasonLabel(en, enLabel), isNot(id));
    }
  });

  test('fullness labels are localized in both locales', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));
    final ruLabels = fullnessLabels(ru);
    final enLabels = fullnessLabels(en);
    expect(fullnessCount, 5);
    expect(ruLabels, hasLength(fullnessCount));
    expect(enLabels, hasLength(fullnessCount));
    final cyrillic = RegExp(r'[А-Яа-яЁё]');
    for (var i = 0; i < fullnessCount; i++) {
      expect(ruLabels[i], isNotEmpty);
      expect(enLabels[i], isNotEmpty);
      expect(ruLabels[i], isNot(enLabels[i]));
      expect(cyrillic.hasMatch(enLabels[i]), isFalse);
    }
  });

  testWidgets('photo view speaks English', (tester) async {
    tester.view.physicalSize = const Size(411, 900);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final file = File(
      '${Directory.systemTemp.path}${Platform.pathSeparator}1734931200000.jpg',
    );
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: PhotoViewPage(file: file, note: null, onChanged: (_) {}),
      ),
    );
    await tester.pump();
    expect(find.text('How did it feel after eating?'), findsOneWidget);
    for (final label in [
      'Hungry',
      'A bit light',
      'Just right',
      'Full',
      'Too much',
    ]) {
      expect(find.text(label), findsOneWidget);
    }
    expect(find.text('Note: what it was and where'), findsOneWidget);
    expect(find.text('В самый раз'), findsNothing);
    for (var i = 1; i <= fullnessCount; i++) {
      expect(
        find.bySemanticsIdentifier('photo-view-fullness-$i'),
        findsOneWidget,
      );
    }
    expect(find.bySemanticsIdentifier('photo-view-note'), findsOneWidget);
    final chip = tester.getSize(
      find.bySemanticsIdentifier('photo-view-fullness-1'),
    );
    expect(chip.height, greaterThanOrEqualTo(48));
    expect(chip.width, greaterThanOrEqualTo(48));
    await tester.tap(find.bySemanticsIdentifier('photo-view-fullness-3'));
    await tester.pump();
    final justRight = tester.widget<ChoiceChip>(find.byType(ChoiceChip).at(2));
    expect(justRight.selected, isTrue);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary shows a localized error with retry', (tester) async {
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const PhotoDiaryPage()),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(find.text('Photo diary'), findsOneWidget);
    expect(find.text('Take a food photo'), findsOneWidget);
    expect(find.text('Could not load the photos.'), findsOneWidget);
    expect(find.text('Try again'), findsOneWidget);
    expect(find.text('Фотодневник'), findsNothing);
    expect(find.text('Повторить'), findsNothing);
    expect(find.bySemanticsIdentifier('photo-diary-capture'), findsOneWidget);
    expect(find.bySemanticsIdentifier('photo-diary-retry'), findsOneWidget);
    final retry = tester.getSize(
      find.bySemanticsIdentifier('photo-diary-retry'),
    );
    expect(retry.height, greaterThanOrEqualTo(48));
    expect(retry.width, greaterThanOrEqualTo(48));
    // Повторная попытка снова показывает загрузку, затем снова ошибку.
    await tester.tap(find.bySemanticsIdentifier('photo-diary-retry'));
    await tester.pump();
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Could not load the photos.'), findsNothing);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(find.text('Could not load the photos.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary shows a localized error in Russian', (tester) async {
    await tester.pumpWidget(lazyApp(home: const PhotoDiaryPage()));
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    expect(find.text('Фотодневник'), findsOneWidget);
    expect(find.text('Снять еду'), findsOneWidget);
    expect(find.text('Не удалось загрузить фото.'), findsOneWidget);
    expect(find.text('Повторить'), findsOneWidget);
    expect(find.text('Could not load the photos.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary lists photos grouped by day', (tester) async {
    tester.view.physicalSize = const Size(411, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final docs = Directory.systemTemp.createTempSync('photo_diary_test');
    addTearDown(() => docs.deleteSync(recursive: true));
    final photos = Directory(
      '${docs.path}${Platform.pathSeparator}${LazyData.photoDirName}',
    )..createSync();
    // Прозрачный PNG 1x1 — чтобы Image.file декодировался в тесте.
    const png1x1 = <int>[
      0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
      0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
      0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
      0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, //
      0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, //
      0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, //
      0x0D, 0x0A, 0x2D, 0xB4, //
      0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82,
    ];
    final morning = DateTime(2026, 12, 23, 9);
    final noon = DateTime(2026, 12, 23, 13);
    final yesterday = DateTime(2026, 12, 22, 19);
    for (final t in [morning, noon, yesterday]) {
      File(
        '${photos.path}${Platform.pathSeparator}${t.millisecondsSinceEpoch}.jpg',
      ).writeAsBytesSync(png1x1);
    }
    File(
      '${docs.path}${Platform.pathSeparator}${LazyData.photoNotesFile}',
    ).writeAsStringSync(
      '{"${morning.millisecondsSinceEpoch}":{"t":"Soup","f":3}}',
    );
    final channel = const MethodChannel('plugins.flutter.io/path_provider');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(
      channel,
      (call) async =>
          call.method == 'getApplicationDocumentsDirectory' ? docs.path : null,
    );
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const PhotoDiaryPage()),
    );
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 300)),
    );
    await tester.pump();
    // Загрузка чередует реальный дисковый ввод-вывод и микрозадачи,
    // поэтому ждём несколько циклов «реальное время + кадр».
    for (var i = 0; i < 8; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 50)),
      );
      await tester.pump();
    }
    expect(find.text('Photo diary'), findsOneWidget);
    expect(find.bySemanticsIdentifier('photo-diary-list'), findsOneWidget);
    expect(find.bySemanticsIdentifier('photo-diary-gallery'), findsNothing);
    expect(find.textContaining('· 2 photos'), findsOneWidget);
    expect(find.textContaining('· 1 photo'), findsOneWidget);
    expect(find.textContaining('фото'), findsNothing);
    expect(find.byIcon(Icons.edit_note), findsOneWidget);

    // Фото с заметкой открывается с выбранной сытостью и текстом.
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    await tester.tap(find.byType(Image).at(1));
    await tester.pumpAndSettle();
    expect(find.bySemanticsIdentifier('photo-view-note'), findsOneWidget);
    expect(find.text('Soup'), findsOneWidget);
    final chip = tester.widget<ChoiceChip>(find.byType(ChoiceChip).at(2));
    expect(chip.selected, isTrue);
    await tester.pageBack();
    await tester.pumpAndSettle();

    // Долгое нажатие открывает диалог удаления на английском.
    await tester.longPress(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete photo?'), findsOneWidget);
    expect(find.text('Cancel'), findsOneWidget);
    expect(find.text('Delete'), findsOneWidget);
    await tester.tap(find.text('Cancel'));
    await tester.pumpAndSettle();
    expect(find.text('Delete photo?'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary shows a localized empty state', (tester) async {
    final fixture = _seedPhotoDiary(const []);
    _serveDocuments(fixture.docs);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const PhotoDiaryPage()),
    );
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    await _settleDiskIo(tester);
    expect(find.text('Photo diary'), findsOneWidget);
    expect(find.textContaining('Just photograph everything'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsOneWidget);
    expect(find.text('Take a food photo'), findsOneWidget);
    expect(find.text('Выбрать из галереи'), findsNothing);
    expect(find.bySemanticsIdentifier('photo-diary-list'), findsNothing);
    expect(find.bySemanticsIdentifier('photo-diary-gallery'), findsOneWidget);
    final gallery = tester.getSize(
      find.bySemanticsIdentifier('photo-diary-gallery'),
    );
    expect(gallery.height, greaterThanOrEqualTo(48));
    expect(gallery.width, greaterThanOrEqualTo(48));
    final fab = tester.getSize(
      find.bySemanticsIdentifier('photo-diary-capture'),
    );
    expect(fab.height, greaterThanOrEqualTo(48));
    // В английской пустой подсказке не должно быть кириллицы.
    final cyrillic = RegExp(r'[А-Яа-яЁё]');
    for (final text in tester.widgetList<Text>(find.byType(Text))) {
      expect(cyrillic.hasMatch(text.data ?? ''), isFalse, reason: text.data);
    }
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary empty state keeps Russian labels', (tester) async {
    final fixture = _seedPhotoDiary(const []);
    _serveDocuments(fixture.docs);
    await tester.pumpWidget(lazyApp(home: const PhotoDiaryPage()));
    await _settleDiskIo(tester);
    expect(find.text('Фотодневник'), findsOneWidget);
    expect(find.textContaining('Просто фотографируйте'), findsOneWidget);
    expect(find.text('Выбрать из галереи'), findsOneWidget);
    expect(find.text('Choose from gallery'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary saves a note edited in the photo view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final taken = DateTime(2026, 12, 23, 13);
    final key = '${taken.millisecondsSinceEpoch}';
    final fixture = _seedPhotoDiary([taken]);
    _serveDocuments(fixture.docs);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const PhotoDiaryPage()),
    );
    await _settleDiskIo(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    expect(find.byIcon(Icons.edit_note), findsNothing);
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    await tester.tap(find.bySemanticsIdentifier('photo-view-fullness-3'));
    await tester.pump();
    await tester.enterText(
      find.bySemanticsIdentifier('photo-view-note'),
      'Soup at home',
    );
    await tester.pump();
    // Две записи подряд (сытость, затем текст): даём обеим завершиться,
    // не открывая файл, пока приложение его переименовывает.
    await _settleDiskIo(tester, cycles: 20);
    expect(_readNotes(fixture.docs), {
      key: {'t': 'Soup at home', 'f': 3},
    });
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.edit_note), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary drops a note cleared in the photo view', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final taken = DateTime(2026, 12, 23, 13);
    final key = '${taken.millisecondsSinceEpoch}';
    final fixture = _seedPhotoDiary(
      [taken],
      notes: {
        key: {'t': 'Soup', 'f': 3},
      },
    );
    _serveDocuments(fixture.docs);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const PhotoDiaryPage()),
    );
    await _settleDiskIo(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    expect(find.byIcon(Icons.edit_note), findsOneWidget);
    await tester.tap(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(find.text('Soup'), findsOneWidget);
    // Снимаем отметку сытости и стираем текст — заметка исчезает.
    await tester.tap(find.bySemanticsIdentifier('photo-view-fullness-3'));
    await tester.pump();
    await tester.enterText(find.bySemanticsIdentifier('photo-view-note'), '');
    await tester.pump();
    await _settleDiskIo(tester, cycles: 20);
    expect(_readNotes(fixture.docs), isEmpty);
    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.byIcon(Icons.edit_note), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('photo diary deletes a photo and its note after confirming', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 1200);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final morning = DateTime(2026, 12, 23, 9);
    final noon = DateTime(2026, 12, 23, 13);
    final morningKey = '${morning.millisecondsSinceEpoch}';
    final noonKey = '${noon.millisecondsSinceEpoch}';
    final fixture = _seedPhotoDiary(
      [morning, noon],
      notes: {
        noonKey: {'t': 'Soup', 'f': 3},
      },
    );
    _serveDocuments(fixture.docs);
    await tester.pumpWidget(
      lazyApp(locale: const Locale('en'), home: const PhotoDiaryPage()),
    );
    await _settleDiskIo(tester);
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 200)),
    );
    await tester.pump();
    // На Windows файл можно удалить, только когда оба превью уже
    // декодированы: незавершённое чтение держит memory-map файла.
    await _waitFor(tester, () {
      final raws = tester.widgetList<RawImage>(find.byType(RawImage));
      return raws.length == 2 && raws.every((r) => r.image != null);
    });
    expect(find.textContaining('· 2 photos'), findsOneWidget);
    expect(find.byIcon(Icons.edit_note), findsOneWidget);
    // Новое фото сверху — первым идёт полуденное с заметкой.
    await tester.longPress(find.byType(Image).first);
    await tester.pumpAndSettle();
    expect(find.text('Delete photo?'), findsOneWidget);
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    // После await _saving в _delete новый заголовок и пропавший значок
    // заметки означают, что файл заметок уже переписан: читаем без гонки.
    await _waitFor(tester, () {
      return find.textContaining('· 1 photo').evaluate().isNotEmpty &&
          find.byIcon(Icons.edit_note).evaluate().isEmpty;
    });
    expect(fixture.files[noonKey]!.existsSync(), isFalse);
    expect(fixture.files[morningKey]!.existsSync(), isTrue);
    expect(_readNotes(fixture.docs), isEmpty);
    expect(find.textContaining('· 1 photo'), findsOneWidget);
    expect(find.textContaining('· 2 photos'), findsNothing);
    expect(find.byIcon(Icons.edit_note), findsNothing);
    await _waitFor(tester, () {
      final raws = tester.widgetList<RawImage>(find.byType(RawImage));
      return raws.length == 1 && raws.every((r) => r.image != null);
    });
    // Последнее фото тоже удаляется, и экран показывает пустое состояние.
    await tester.longPress(find.byType(Image).first);
    await tester.pumpAndSettle();
    await tester.tap(find.text('Delete'));
    await tester.pumpAndSettle();
    await _waitFor(tester, () {
      return !fixture.files[morningKey]!.existsSync() &&
          find
              .bySemanticsIdentifier('photo-diary-gallery')
              .evaluate()
              .isNotEmpty;
    });
    expect(fixture.files[morningKey]!.existsSync(), isFalse);
    expect(find.bySemanticsIdentifier('photo-diary-list'), findsNothing);
    expect(find.bySemanticsIdentifier('photo-diary-gallery'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}

/// Прозрачный PNG 1×1, чтобы Image.file декодировался в тесте.
const _png1x1 = <int>[
  0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A, //
  0x00, 0x00, 0x00, 0x0D, 0x49, 0x48, 0x44, 0x52, //
  0x00, 0x00, 0x00, 0x01, 0x00, 0x00, 0x00, 0x01, //
  0x08, 0x06, 0x00, 0x00, 0x00, 0x1F, 0x15, 0xC4, 0x89, //
  0x00, 0x00, 0x00, 0x0A, 0x49, 0x44, 0x41, 0x54, //
  0x78, 0x9C, 0x63, 0x00, 0x01, 0x00, 0x00, 0x05, 0x00, 0x01, //
  0x0D, 0x0A, 0x2D, 0xB4, //
  0x00, 0x00, 0x00, 0x00, 0x49, 0x45, 0x4E, 0x44, 0xAE, 0x42, 0x60, 0x82, //
];

class _PhotoDiaryFixture {
  final Directory docs;
  final Map<String, File> files;
  _PhotoDiaryFixture(this.docs, this.files);
}

/// Временная папка документов с фото `<epochMs>.jpg` и файлом заметок.
_PhotoDiaryFixture _seedPhotoDiary(
  List<DateTime> times, {
  Map<String, Object> notes = const {},
}) {
  final docs = Directory.systemTemp.createTempSync('photo_diary_test');
  addTearDown(() {
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });
  final photos = Directory(
    '${docs.path}${Platform.pathSeparator}${LazyData.photoDirName}',
  )..createSync(recursive: true);
  final files = <String, File>{};
  for (final t in times) {
    final key = '${t.millisecondsSinceEpoch}';
    files[key] = File('${photos.path}${Platform.pathSeparator}$key.jpg')
      ..writeAsBytesSync(_png1x1);
  }
  _notesFile(docs).writeAsStringSync(jsonEncode(notes), flush: true);
  return _PhotoDiaryFixture(docs, files);
}

File _notesFile(Directory docs) =>
    File('${docs.path}${Platform.pathSeparator}${LazyData.photoNotesFile}');

Map<String, dynamic> _readNotes(Directory docs) {
  final f = _notesFile(docs);
  if (!f.existsSync()) return {};
  return (jsonDecode(f.readAsStringSync()) as Map).cast<String, dynamic>();
}

/// Подменяет path_provider так, чтобы документами была папка [docs].
void _serveDocuments(Directory docs) {
  final channel = const MethodChannel('plugins.flutter.io/path_provider');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    channel,
    (call) async =>
        call.method == 'getApplicationDocumentsDirectory' ? docs.path : null,
  );
  addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
}

/// Загрузка чередует реальный дисковый ввод-вывод и микрозадачи,
/// поэтому ждём несколько циклов «реальное время + кадр».
Future<void> _settleDiskIo(WidgetTester tester, {int cycles = 8}) async {
  for (var i = 0; i < cycles; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

/// Ждёт, пока условие [ready] станет истинным, чередуя реальное время и кадры.
/// Нужен для декодирования фото (`RawImage`) и ожидания UI-признаков.
Future<void> _waitFor(WidgetTester tester, bool Function() ready) async {
  for (var i = 0; i < 60; i++) {
    if (ready()) return;
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 25)),
    );
    await tester.pump();
  }
}
