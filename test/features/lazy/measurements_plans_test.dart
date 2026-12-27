import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/first_steps.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/if_then_plans.dart';
import 'package:opennutritracker/features/lazy/measurements.dart';
import 'package:opennutritracker/generated/l10n.dart';

import 'l10n_harness.dart';

void main() {
  group('waist', () {
    test('input accepts comma or dot and rejects nonsense', () {
      expect(parseWaist('92'), 92.0);
      expect(parseWaist('92,5'), 92.5);
      expect(parseWaist(' 92.46 '), 92.5);
      expect(parseWaist('abc'), isNull);
      expect(parseWaist(''), isNull);
      expect(parseWaist('20'), isNull);
      expect(parseWaist('250'), isNull);
    });

    test('one entry per day, sorted by date', () {
      var items = <WaistEntry>[];
      items = addWaist(items, WaistEntry(DateTime(2026, 12, 20, 9), 96));
      items = addWaist(items, WaistEntry(DateTime(2026, 12, 1, 9), 98));
      items = addWaist(items, WaistEntry(DateTime(2026, 12, 20, 21), 95.5));
      expect([for (final e in items) e.cm], [98, 95.5]);
    });

    test('stored list survives a round trip and ignores garbage', () {
      final items = [
        WaistEntry(DateTime(2026, 12, 1), 98),
        WaistEntry(DateTime(2026, 12, 20), 95.5),
      ];
      final restored = waistFromJson([
        for (final e in items.reversed) e.toJson(),
        'oops',
        {'d': 'not a date', 'cm': 90},
        {'d': '2026-12-21'},
      ]);
      expect([for (final e in restored) e.cm], [98, 95.5]);
      expect(restored.first.date, DateTime(2026, 12, 1));
      expect(waistFromJson(null), isEmpty);
    });

    test('ratio matches the NICE worked example', () {
      expect(waistToHeight(96.5, 170), closeTo(0.57, 0.005));
      expect(waistToHeight(null, 170), isNull);
      expect(waistToHeight(90, null), isNull);
      expect(waistToHeight(90, 1.7), isNull);
    });

    test('risk bands follow NICE boundaries', () {
      expect(waistRisk(0.39), WaistRisk.belowRange);
      expect(waistRisk(0.4), WaistRisk.healthy);
      expect(waistRisk(0.49), WaistRisk.healthy);
      expect(waistRisk(0.5), WaistRisk.increased);
      expect(waistRisk(0.59), WaistRisk.increased);
      expect(waistRisk(0.6), WaistRisk.high);
      final ru = lookupS(const Locale('ru'));
      final en = lookupS(const Locale('en'));
      for (final r in WaistRisk.values) {
        expect(waistRiskText(ru, r), isNotEmpty);
        final english = waistRiskText(en, r);
        expect(english, isNotEmpty);
        expect(RegExp('[А-Яа-яЁё]').hasMatch(english), isFalse);
      }
    });

    testWidgets('dialog validates and returns centimetres', (tester) async {
      double? result;
      await tester.pumpWidget(
        lazyApp(
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showDialog<double>(
                context: context,
                builder: (_) => const WaistDialog(),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), '300');
      await tester.tap(find.text('Сохранить'));
      await tester.pump();
      expect(find.text('Введите число от 40 до 200'), findsOneWidget);
      await tester.enterText(find.byType(TextField), '92,5');
      await tester.tap(find.text('Сохранить'));
      await tester.pumpAndSettle();
      expect(result, 92.5);
    });

    testWidgets('dialog speaks English and validates range', (tester) async {
      double? result;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: Builder(
            builder: (context) => TextButton(
              onPressed: () async => result = await showDialog<double>(
                context: context,
                builder: (_) => const WaistDialog(initial: 92.5),
              ),
              child: const Text('open'),
            ),
          ),
        ),
      );
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
      expect(find.text('Waist circumference'), findsOneWidget);
      expect(find.text('Cancel'), findsOneWidget);
      expect(find.text('Save'), findsOneWidget);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller?.text,
        '92.5',
      );
      await tester.enterText(find.byType(TextField), '300');
      await tester.tap(find.text('Save'));
      await tester.pump();
      expect(find.text('Enter a number from 40 to 200'), findsOneWidget);
      expect(find.text('Введите число от 40 до 200'), findsNothing);
      await tester.enterText(find.byType(TextField), '92.5');
      await tester.tap(find.text('Save'));
      await tester.pumpAndSettle();
      expect(result, 92.5);
    });

    testWidgets('card shows ratio, verdict and change', (tester) async {
      tester.view.physicalSize = const Size(411, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var taps = 0;
      await tester.pumpWidget(
        lazyApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: WaistCard(
                entries: [
                  WaistEntry(DateTime(2026, 11, 1), 99),
                  WaistEntry(DateTime(2026, 12, 20), 96.5),
                ],
                heightCm: 170,
                onAdd: () => taps++,
              ),
            ),
          ),
        ),
      );
      expect(find.text('96,5 см'), findsWidgets);
      expect(find.text('−2,5 см с первого замера'), findsOneWidget);
      expect(find.textContaining('Талия к росту: 0,57'), findsOneWidget);
      expect(find.textContaining('риск для здоровья повышен'), findsOneWidget);
      expect(find.text('0,4'), findsOneWidget);
      expect(find.text('20.12.2026'), findsOneWidget);
      await tester.tap(find.text('Записать талию'));
      expect(taps, 1);
    });

    testWidgets('card speaks English with localized numbers and dates', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 1600);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: Scaffold(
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
        ),
      );
      expect(find.text('Waist circumference'), findsOneWidget);
      expect(find.text('96.5 cm'), findsWidgets);
      expect(find.text('−2.5 cm since the first measurement'), findsOneWidget);
      expect(
        find.textContaining('Waist-to-height ratio: 0.57'),
        findsOneWidget,
      );
      expect(find.textContaining('health risk is increased'), findsOneWidget);
      expect(find.text('0.4'), findsOneWidget);
      expect(find.text('0,4'), findsNothing);
      expect(find.text('Log waist'), findsOneWidget);
      expect(find.text('History'), findsOneWidget);
      expect(find.text('12/20/2026'), findsOneWidget);
      expect(find.text('96,5 см'), findsNothing);
      expect(find.text('История'), findsNothing);
      expect(find.text('Записать талию'), findsNothing);
    });
  });

  group('if-then plans', () {
    final ru = lookupS(const Locale('ru'));
    final en = lookupS(const Locale('en'));

    test('own list toggles and is capped', () {
      var own = <String>[];
      own = togglePlan(own, 'evening');
      own = togglePlan(own, 'overate');
      own = togglePlan(own, 'feast');
      expect(own, ['evening', 'overate', 'feast']);
      final capped = togglePlan(own, 'tired');
      expect(identical(capped, own), isTrue);
      expect(togglePlan(own, 'overate'), ['evening', 'feast']);
    });

    test('unknown ids from storage are dropped', () {
      expect(plansFromJson(['evening', 'nope', 3, 'stress']), [
        'evening',
        'stress',
      ]);
      expect(plansFromJson('x'), isEmpty);
    });

    test('plans replace a behaviour instead of forbidding it', () {
      final ruPlans = ifThenPlans(ru);
      final enPlans = ifThenPlans(en);
      expect([for (final p in ruPlans) p.id], [for (final p in enPlans) p.id]);
      for (final plans in [ruPlans, enPlans]) {
        final ids = <String>{};
        for (final p in plans) {
          expect(ids.add(p.id), isTrue, reason: 'duplicate id ${p.id}');
          expect(
            p.action.contains(RegExp('не (буду|стану|ем|съем)')),
            isFalse,
            reason: p.id,
          );
          expect(
            p.action.contains(RegExp(r"\b(won't|will not|never)\b")),
            isFalse,
            reason: p.id,
          );
        }
      }
    });

    test('sentence reads naturally', () {
      IfThenPlan overate(S s) =>
          ifThenPlans(s).firstWhere((p) => p.id == 'overate');
      expect(
        planSentence(ru, overate(ru)),
        'Если вчера я переел — сегодня ем как обычно, без голодания и «отработки».',
      );
      expect(
        planSentence(en, overate(en)),
        'If you overate yesterday — eat as usual today, without fasting or '
        '“making up for it”.',
      );
    });

    testWidgets('a fourth plan is refused with an explanation', (tester) async {
      tester.view.physicalSize = const Size(411, 4000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        lazyApp(
          home: const IfThenPlansPage(
            initialOwn: ['evening', 'overate', 'feast'],
          ),
        ),
      );
      expect(find.text('Мои планы'), findsOneWidget);
      await tester.tap(find.text('Нет сил готовить'));
      await tester.pump();
      expect(find.textContaining('Трёх планов достаточно'), findsOneWidget);
    });

    testWidgets('plans screen speaks English and labels its cards', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 5000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const IfThenPlansPage(initialOwn: ['evening', 'overate']),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('Tricky moments'), findsOneWidget);
      expect(
        find.textContaining(
          'A decision made in advance does not need willpower',
        ),
        findsOneWidget,
      );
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
      expect(
        find.textContaining('In a meta-analysis of 23 studies'),
        findsOneWidget,
      );
      expect(find.text('Adriaanse et al., Appetite, 2011'), findsOneWidget);
      expect(find.text('Мои планы'), findsNothing);
      expect(find.text('Вечером тянет на сладкое'), findsNothing);
      expect(find.bySemanticsIdentifier('plans-card-evening'), findsOneWidget);
      expect(find.bySemanticsIdentifier('plans-card-overate'), findsOneWidget);
      expect(find.bySemanticsIdentifier('plans-card-feast'), findsOneWidget);
      expect(find.bySemanticsIdentifier('plans-source'), findsOneWidget);
      final card = tester.getSize(
        find.bySemanticsIdentifier('plans-card-evening'),
      );
      expect(card.height, greaterThanOrEqualTo(48));
      expect(card.width, greaterThanOrEqualTo(48));
      final source = tester.getSize(find.bySemanticsIdentifier('plans-source'));
      expect(source.height, greaterThanOrEqualTo(48));
      expect(source.width, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  });

  group('pause before eating', () {
    test('countdown format', () {
      expect(formatCountdown(600), '10:00');
      expect(formatCountdown(59), '0:59');
      expect(formatCountdown(0), '0:00');
    });

    testWidgets('runs for ten minutes and ends without judgement', (
      tester,
    ) async {
      var now = DateTime(2026, 12, 25, 20);
      await tester.pumpWidget(
        MaterialApp(home: HungerCheckInPage(now: () => now)),
      );
      await tester.pump();
      expect(find.text('Пауза 10 минут'), findsNothing);
      // Сдвигаем шкалу голода к минимуму: пауза предлагается только тогда.
      await tester.drag(find.byType(Slider), const Offset(-600, 0));
      await tester.pump();
      await tester.tap(find.text('Пауза 10 минут'));
      await tester.pump();
      expect(find.text('10:00'), findsOneWidget);
      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('9:59'), findsOneWidget);
      now = now.add(const Duration(minutes: 10));
      await tester.pump(const Duration(seconds: 1));
      expect(find.textContaining('Пауза закончилась'), findsOneWidget);
      expect(find.text('Пауза 10 минут'), findsNothing);
    });

    testWidgets('can be stopped', (tester) async {
      await tester.pumpWidget(const MaterialApp(home: HungerCheckInPage()));
      await tester.pump();
      await tester.drag(find.byType(Slider), const Offset(-600, 0));
      await tester.pump();
      await tester.tap(find.text('Пауза 10 минут'));
      await tester.pump();
      await tester.tap(find.text('Остановить'));
      await tester.pump();
      expect(find.text('Пауза 10 минут'), findsOneWidget);
    });
  });

  test('first steps count', () {
    const none = FirstSteps(
      weighed: false,
      photographed: false,
      habitPicked: false,
    );
    expect(none.done, 0);
    expect(none.complete, isFalse);
    const all = FirstSteps(
      weighed: true,
      photographed: true,
      habitPicked: true,
    );
    expect(all.done, 3);
    expect(all.complete, isTrue);
  });
}
