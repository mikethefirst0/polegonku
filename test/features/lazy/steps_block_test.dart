import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/micro_activities.dart';
import 'package:opennutritracker/features/lazy/steps_health.dart';

import 'l10n_harness.dart';

class _FakeStepsHealth implements StepsHealth {
  @override
  final bool isSupported;
  bool grant;
  Object? requestError;
  Object? readError;
  List<({DateTime day, int steps})> days;
  int requests = 0;
  int reads = 0;
  DateTime? from;
  DateTime? to;

  _FakeStepsHealth({
    this.isSupported = true,
    this.grant = true,
    this.days = const [],
  });

  @override
  Future<bool> requestPermission() async {
    requests++;
    if (requestError != null) throw requestError!;
    return grant;
  }

  @override
  Future<List<({DateTime day, int steps})>> readDailySteps({
    required DateTime from,
    required DateTime to,
  }) async {
    reads++;
    this.from = from;
    this.to = to;
    if (readError != null) throw readError!;
    return days;
  }
}

final _now = DateTime(2026, 12, 27, 12);

Future<void> _pumpPage(
  WidgetTester tester,
  _FakeStepsHealth fake, {
  double textScale = 1,
  Locale locale = const Locale('ru'),
}) async {
  await tester.pumpWidget(
    lazyApp(
      locale: locale,
      theme: ThemeData(useMaterial3: true),
      home: MediaQuery.withClampedTextScaling(
        minScaleFactor: textScale,
        maxScaleFactor: textScale,
        child: MicroActivitiesPage(stepsHealth: fake, now: () => _now),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('does not ask for steps until the button is tapped', (
    tester,
  ) async {
    final fake = _FakeStepsHealth(
      days: [
        (day: DateTime(2026, 12, 21), steps: 1000),
        (day: DateTime(2026, 12, 27), steps: 234),
      ],
    );
    await _pumpPage(tester, fake);

    expect(fake.requests, 0);
    expect(fake.reads, 0);
    expect(find.byKey(const ValueKey('steps-card')), findsOneWidget);
    expect(find.text('Показать шаги'), findsOneWidget);

    await tester.tap(find.text('Показать шаги'));
    await tester.pumpAndSettle();

    expect(fake.requests, 1);
    expect(fake.reads, 1);
    expect(fake.from, DateTime(2026, 12, 21));
    expect(fake.to, DateTime(2026, 12, 28));
    expect(find.text('234 шага'), findsOneWidget);
    expect(find.text('1234 шага'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('denied access is neutral, reads nothing and can be retried', (
    tester,
  ) async {
    final fake = _FakeStepsHealth(
      grant: false,
      days: [
        (day: DateTime(2026, 12, 21), steps: 1000),
        (day: DateTime(2026, 12, 27), steps: 234),
      ],
    );
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать шаги'));
    await tester.pumpAndSettle();

    expect(fake.requests, 1);
    expect(fake.reads, 0);
    expect(
      find.text('Доступ к шагам не выдан. Можно разрешить его позже.'),
      findsOneWidget,
    );
    expect(find.text('Напоминать размяться'), findsOneWidget);

    fake.grant = true;
    await tester.tap(find.text('Разрешить'));
    await tester.pumpAndSettle();

    expect(fake.requests, 2);
    expect(fake.reads, 1);
    expect(find.text('1234 шага'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('zero totals show a quiet no-data note', (tester) async {
    final fake = _FakeStepsHealth(days: [(day: _now, steps: 0)]);
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать шаги'));
    await tester.pumpAndSettle();

    expect(find.text('Пока нет данных о шагах.'), findsOneWidget);
    expect(find.text('Обновить'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unavailable Health Connect leaves the rest of the screen', (
    tester,
  ) async {
    final fake = _FakeStepsHealth()
      ..requestError = PlatformException(
        code: 'health_connect_unavailable',
        message: 'not available',
      );
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать шаги'));
    await tester.pumpAndSettle();

    expect(
      find.text(
        'Шаги сейчас недоступны: Health Connect не найден или не поддерживается.',
      ),
      findsOneWidget,
    );
    expect(find.text('Повторить'), findsOneWidget);
    expect(find.text('Напоминать размяться'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('a read failure is shown inside the card only', (tester) async {
    final fake = _FakeStepsHealth()..readError = StateError('read failed');
    await _pumpPage(tester, fake);

    await tester.tap(find.text('Показать шаги'));
    await tester.pumpAndSettle();

    expect(fake.reads, 1);
    expect(
      find.text('Не удалось прочитать шаги. Попробуйте ещё раз позже.'),
      findsOneWidget,
    );
    expect(find.text('Напоминать размяться'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('unsupported platforms hide the block without calling out', (
    tester,
  ) async {
    final fake = _FakeStepsHealth(isSupported: false);
    await _pumpPage(tester, fake);

    expect(find.byKey(const ValueKey('steps-card')), findsNothing);
    expect(fake.requests, 0);
    expect(find.text('Напоминать размяться'), findsOneWidget);
  });

  testWidgets('steps buttons expose stable identifiers and 48dp targets', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    final fake = _FakeStepsHealth(grant: false);
    await _pumpPage(tester, fake);

    try {
      final show = find.bySemanticsIdentifier('movement-steps-show');
      expect(show, findsOneWidget);
      expect(tester.getSemantics(show).rect.height, greaterThanOrEqualTo(48));

      await tester.tap(show);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier('movement-steps-allow'),
        findsOneWidget,
      );

      fake
        ..grant = true
        ..days = [(day: _now, steps: 1234)];
      await tester.tap(find.bySemanticsIdentifier('movement-steps-allow'));
      await tester.pumpAndSettle();

      final refresh = find.bySemanticsIdentifier('movement-steps-refresh');
      expect(refresh, findsOneWidget);
      expect(
        tester.getSemantics(refresh).rect.height,
        greaterThanOrEqualTo(48),
      );

      fake.requestError = PlatformException(code: 'health_connect_unavailable');
      await tester.tap(refresh);
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier('movement-steps-retry'),
        findsOneWidget,
      );

      fake.requestError = null;
      fake.readError = StateError('read failed');
      await tester.tap(find.bySemanticsIdentifier('movement-steps-retry'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier('movement-steps-retry'),
        findsOneWidget,
      );
    } finally {
      handle.dispose();
    }
  });

  testWidgets('steps card fits a narrow screen at 2x text', (tester) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final fake = _FakeStepsHealth(
      days: [
        (day: DateTime(2026, 12, 21), steps: 123456),
        (day: DateTime(2026, 12, 27), steps: 23456),
      ],
    );
    await _pumpPage(tester, fake, textScale: 2);

    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('Показать шаги'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Показать шаги'));
    await tester.pumpAndSettle();

    expect(find.text('23456 шагов'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('english locale shows english copy and plural forms', (
    tester,
  ) async {
    final fake = _FakeStepsHealth(
      days: [
        (day: DateTime(2026, 12, 21), steps: 1000),
        (day: DateTime(2026, 12, 27), steps: 234),
      ],
    );
    await _pumpPage(tester, fake, locale: const Locale('en'));

    expect(find.text('Easy movement'), findsOneWidget);
    expect(find.text('Remind me to move'), findsOneWidget);
    expect(find.text('Show steps'), findsOneWidget);

    await tester.tap(find.text('Show steps'));
    await tester.pumpAndSettle();

    expect(find.text('Today'), findsOneWidget);
    expect(find.text('This week'), findsOneWidget);
    expect(find.text('234 steps'), findsOneWidget);
    expect(find.text('1234 steps'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
