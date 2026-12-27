import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/weight_health.dart';

import 'l10n_harness.dart';

class _FakeWeightHealth implements WeightHealth {
  @override
  final bool isSupported;
  bool grant;
  Object? requestError;
  Object? readError;
  LatestWeight? latest;
  int requests = 0;
  int reads = 0;
  DateTime? from;
  DateTime? to;

  _FakeWeightHealth({this.isSupported = true, this.grant = true, this.latest});

  @override
  Future<bool> requestPermission() async {
    requests++;
    if (requestError != null) throw requestError!;
    return grant;
  }

  @override
  Future<LatestWeight?> readLatestWeight({
    required DateTime from,
    required DateTime to,
  }) async {
    reads++;
    this.from = from;
    this.to = to;
    if (readError != null) throw readError!;
    return latest;
  }
}

final _now = DateTime(2026, 12, 27, 12);
final _measuredAt = DateTime(2026, 12, 26, 7, 30);

LatestWeight get _weight => (time: _measuredAt, kilograms: 85.4);

Future<void> _pumpPage(
  WidgetTester tester,
  _FakeWeightHealth fake, {
  double textScale = 1,
  Future<void> Function(DateTime day, double kilograms)? saveWeight,
  Locale locale = const Locale('ru'),
}) async {
  await tester.pumpWidget(
    lazyApp(
      locale: locale,
      theme: ThemeData(useMaterial3: true),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: MicroActivitiesPage(
          weightHealth: fake,
          saveWeight: saveWeight ?? (_, _) async {},
          now: () => _now,
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('does not ask for weight until the button is tapped', (
    tester,
  ) async {
    final fake = _FakeWeightHealth(latest: _weight);
    await _pumpPage(tester, fake);

    expect(fake.requests, 0);
    expect(fake.reads, 0);
    expect(find.byKey(const ValueKey('weight-card')), findsOneWidget);
    expect(find.text('Показать вес'), findsOneWidget);

    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();

    expect(fake.requests, 1);
    expect(fake.reads, 1);
    expect(fake.from, DateTime(2026, 9, 28));
    expect(fake.to, DateTime(2026, 12, 28));
    expect(find.text('85,4 кг'), findsOneWidget);
    expect(find.text('Последнее взвешивание: 26.12.2026'), findsOneWidget);
    expect(find.text('Записать вес'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('denied access is neutral, reads nothing and can be retried', (
    tester,
  ) async {
    final fake = _FakeWeightHealth(grant: false, latest: _weight);
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();

    expect(fake.requests, 1);
    expect(fake.reads, 0);
    expect(
      find.text('Доступ к весу не выдан. Можно разрешить его позже.'),
      findsOneWidget,
    );
    expect(find.text('Напоминать размяться'), findsOneWidget);

    fake.grant = true;
    await tester.tap(find.text('Разрешить'));
    await tester.pumpAndSettle();

    expect(fake.requests, 2);
    expect(fake.reads, 1);
    expect(find.text('85,4 кг'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('no readings show a quiet no-data note', (tester) async {
    final fake = _FakeWeightHealth();
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();

    expect(find.text('Пока нет данных о весе.'), findsOneWidget);
    expect(find.text('Обновить'), findsOneWidget);
    expect(find.text('Записать вес'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable Health Connect leaves the rest of the screen', (
    tester,
  ) async {
    final fake = _FakeWeightHealth()
      ..requestError = PlatformException(
        code: 'health_connect_unavailable',
        message: 'not available',
      );
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Вес сейчас недоступен: Health Connect не найден или не поддерживается.',
      ),
      findsOneWidget,
    );
    expect(find.text('Повторить'), findsOneWidget);
    expect(find.text('Напоминать размяться'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a read failure is shown inside the card only', (tester) async {
    final fake = _FakeWeightHealth()..readError = StateError('read failed');
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();

    expect(fake.reads, 1);
    expect(
      find.text('Не удалось прочитать вес. Попробуйте ещё раз позже.'),
      findsOneWidget,
    );
    expect(find.text('Напоминать размяться'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unsupported platforms hide the block without calling out', (
    tester,
  ) async {
    final fake = _FakeWeightHealth(isSupported: false, latest: _weight);
    await _pumpPage(tester, fake);

    expect(find.byKey(const ValueKey('weight-card')), findsNothing);
    expect(fake.requests, 0);
    expect(find.text('Напоминать размяться'), findsOneWidget);
  });

  testWidgets('saving copies the reading and its day into the diary', (
    tester,
  ) async {
    final saved = <({DateTime day, double kilograms})>[];
    final fake = _FakeWeightHealth(latest: _weight);
    await _pumpPage(
      tester,
      fake,
      saveWeight: (day, kilograms) async {
        saved.add((day: day, kilograms: kilograms));
      },
    );

    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать вес'));
    await tester.pumpAndSettle();

    expect(saved, [(day: _measuredAt, kilograms: 85.4)]);
    expect(find.text('Вес записан в дневник.'), findsOneWidget);
    expect(find.text('Вес записан.'), findsOneWidget);
    expect(find.text('Записать вес'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a failed save keeps the save button and reports it', (
    tester,
  ) async {
    final fake = _FakeWeightHealth(latest: _weight);
    await _pumpPage(
      tester,
      fake,
      saveWeight: (_, _) async => throw StateError('disk full'),
    );

    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать вес'));
    await tester.pumpAndSettle();

    expect(find.text('Не удалось записать вес.'), findsOneWidget);
    expect(find.text('Записать вес'), findsOneWidget);
    expect(find.text('Вес записан в дневник.'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('weight buttons expose stable identifiers and 48dp targets', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final fake = _FakeWeightHealth(grant: false, latest: _weight);
    await _pumpPage(tester, fake);

    try {
      final show = find.bySemanticsIdentifier('movement-weight-show');
      expect(show, findsOneWidget);
      expect(tester.getSemantics(show).rect.height, greaterThanOrEqualTo(48));

      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier('movement-weight-allow'),
        findsOneWidget,
      );

      fake.grant = true;
      await tester.tap(find.bySemanticsIdentifier('movement-weight-allow'));
      await tester.pumpAndSettle();

      final save = find.bySemanticsIdentifier('movement-weight-save');
      expect(save, findsOneWidget);
      expect(tester.getSemantics(save).rect.height, greaterThanOrEqualTo(48));

      final refresh = find.bySemanticsIdentifier('movement-weight-refresh');
      expect(refresh, findsOneWidget);
      expect(
        tester.getSemantics(refresh).rect.height,
        greaterThanOrEqualTo(48),
      );

      fake.requestError = PlatformException(code: 'health_connect_unavailable');
      await tester.ensureVisible(refresh);
      await tester.pumpAndSettle();
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier('movement-weight-retry'),
        findsOneWidget,
      );

      fake.requestError = null;
      fake.readError = StateError('read failed');
      final retry = find.bySemanticsIdentifier('movement-weight-retry');
      await tester.ensureVisible(retry);
      await tester.pumpAndSettle();
      await tester.tap(retry);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier('movement-weight-retry'),
        findsOneWidget,
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('weight card fits a narrow screen at 2x text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = _FakeWeightHealth(latest: _weight);
    await _pumpPage(tester, fake, textScale: 2);

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Показать вес'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Показать вес'));
    await tester.pumpAndSettle();

    expect(find.text('85,4 кг'), findsOneWidget);
    expect(tester.takeException(), isNull);

    await tester.ensureVisible(find.text('Записать вес'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Записать вес'));
    await tester.pumpAndSettle();

    expect(find.text('Вес записан в дневник.'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('english locale shows english copy and date format', (
    tester,
  ) async {
    final fake = _FakeWeightHealth(latest: _weight);
    await _pumpPage(tester, fake, locale: const Locale('en'));

    expect(find.text('Easy movement'), findsOneWidget);
    expect(find.text('Show weight'), findsOneWidget);

    await tester.tap(find.text('Show weight'));
    await tester.pumpAndSettle();

    expect(find.text('85.4 kg'), findsOneWidget);
    expect(find.text('Last weigh-in: 12/26/2026'), findsOneWidget);
    expect(find.text('Save weight'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
