import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/trend_chart.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';
import 'package:opennutritracker/features/lazy/product_sets.dart';
import 'package:opennutritracker/features/lazy/support_page.dart';

/// Регрессия на «RenderFlex overflowed»: любой overflow в тесте — исключение.
void main() {
  const sizes = [Size(320, 640), Size(411, 891), Size(800, 1280)];
  final pages = <String, Widget>{
    'product sets': const ProductSetsPage(),
    'micro activities': const MicroActivitiesPage(),
    'support': const SupportPage(),
    'hunger check-in': const HungerCheckInPage(),
    'trend chart': Scaffold(
      body: TrendChart(
        points: emaTrend([
          for (var i = 0; i < 40; i++)
            (
              DateTime(2026, 1, 1).add(Duration(days: i)),
              90 - i * 0.1 + (i % 3) * 0.4,
            ),
        ]),
      ),
    ),
  };

  for (final size in sizes) {
    for (final scale in [1.0, 1.3]) {
      for (final e in pages.entries) {
        testWidgets('${e.key} fits ${size.width.toInt()}px @${scale}x', (
          tester,
        ) async {
          tester.view.physicalSize = size;
          tester.view.devicePixelRatio = 1;
          addTearDown(tester.view.reset);
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(useMaterial3: true),
              home: MediaQuery.withClampedTextScaling(
                minScaleFactor: scale,
                maxScaleFactor: scale,
                child: e.value,
              ),
            ),
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        });
      }
    }
  }

  testWidgets('product shop sheet opens', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: ProductSetsPage()));
    await tester.tap(find.byTooltip('Где купить').first);
    await tester.pumpAndSettle();
    expect(find.text('Ozon'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
