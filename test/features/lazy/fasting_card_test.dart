import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/fasting/domain/entity/fasting_session_entity.dart';
import 'package:opennutritracker/features/fasting/domain/usecase/get_active_fasting_session_usecase.dart';
import 'package:opennutritracker/features/lazy/fasting_card.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';
import 'package:opennutritracker/features/lazy/week_summary.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';

import 'l10n_harness.dart';

class _FakeUser implements GetUserUsecase {
  @override
  Future<UserEntity> getUserData() async => UserEntity(
    birthday: DateTime(1990, 1, 1),
    heightCM: 170,
    weightKG: 90,
    gender: UserGenderEntity.male,
    goal: UserWeightGoalEntity.loseWeight,
    pal: UserPALEntity.sedentary,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeConfig implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    dayStartOffsetHours: 4,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWeightLog implements GetWeightLogUsecase {
  @override
  Future<List<WeightLogEntity>> getAllEntries() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyIntake implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getBreakfastIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  Future<List<IntakeEntity>> getLunchIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  Future<List<IntakeEntity>> getDinnerIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  Future<List<IntakeEntity>> getSnackIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeFast implements GetActiveFastingSessionUseCase {
  _FakeFast([this.session]);

  FastingSessionEntity? session;
  bool fail = false;

  @override
  Future<FastingSessionEntity?> call() async {
    if (fail) throw StateError('fasting session is unreadable');
    return session;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Активная сессия, которая началась [elapsed] тому назад.
FastingSessionEntity _session({
  Duration elapsed = const Duration(hours: 2),
  int targetMinutes = 16 * 60,
}) => FastingSessionEntity(
  id: 'fast-1',
  startedAt: DateTime.now().subtract(elapsed),
  targetDurationMinutes: targetMinutes,
);

Widget _card({
  Duration elapsed = const Duration(hours: 6),
  Duration target = const Duration(hours: 16),
  VoidCallback? onOpen,
}) => Scaffold(
  body: Center(
    child: FastingCard(
      elapsed: elapsed,
      target: target,
      onOpen: onOpen ?? () {},
    ),
  ),
);

Widget _lazyView({
  Duration? fastingElapsed,
  Duration? fastingTarget,
  VoidCallback? onOpenFasting,
}) => Scaffold(
  body: LazyView(
    now: DateTime(2026, 12, 23),
    trend: const [],
    sources: const [],
    habit: const HabitState(),
    photosToday: 0,
    week: const WeekSummary(),
    onQuickPhoto: () {},
    onOpenAdaptiveGoal: () {},
    onToggleHabitToday: () {},
    onPickHabit: (_) {},
    fastingElapsed: fastingElapsed,
    fastingTarget: fastingTarget,
    onOpenFasting: onOpenFasting,
  ),
);

void main() {
  group('fastingProgress', () {
    test('is the share of the target, clamped to 0..1', () {
      const target = Duration(hours: 16);
      expect(fastingProgress(const Duration(hours: 8), target), 0.5);
      expect(fastingProgress(const Duration(hours: 16), target), 1);
      expect(fastingProgress(const Duration(hours: 20), target), 1);
      expect(fastingProgress(Duration.zero, target), 0);
      expect(fastingProgress(const Duration(minutes: -5), target), 0);
    });

    test('is 0 for a zero or negative target', () {
      expect(fastingProgress(const Duration(hours: 2), Duration.zero), 0);
      expect(
        fastingProgress(const Duration(hours: 2), const Duration(minutes: -1)),
        0,
      );
    });
  });

  group('fastingRemainingLabel', () {
    test('formats hours and minutes like the home chip', () {
      expect(
        fastingRemainingLabel(const Duration(hours: 3, minutes: 20)),
        '3h 20m',
      );
      expect(fastingRemainingLabel(const Duration(minutes: 45)), '45m');
      expect(fastingRemainingLabel(Duration.zero), '0m');
      expect(fastingRemainingLabel(const Duration(seconds: 59)), '0m');
      expect(fastingRemainingLabel(const Duration(hours: 16)), '16h 0m');
    });

    test('clamps a negative remainder to zero', () {
      expect(fastingRemainingLabel(const Duration(minutes: -10)), '0m');
    });
  });

  group('FastingCard', () {
    testWidgets('shows the English title, remaining time and progress', (
      tester,
    ) async {
      var taps = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(onOpen: () => taps++),
        ),
      );
      expect(find.text('Fasting timer'), findsOneWidget);
      expect(find.text('10h 0m remaining'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, closeTo(0.375, 1e-9));
      expect(find.byIcon(Icons.timer_rounded), findsOneWidget);

      final card = find.bySemanticsIdentifier('lazy-fasting-card');
      expect(card, findsOneWidget);
      await tester.tap(card);
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('speaks Russian', (tester) async {
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: _card(
            elapsed: const Duration(hours: 2),
            target: const Duration(hours: 16),
          ),
        ),
      );
      expect(find.text('Таймер голодания'), findsOneWidget);
      expect(find.text('осталось 14h 0m'), findsOneWidget);
      expect(find.byIcon(Icons.chevron_right), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('is a tap target of at least 48dp', (tester) async {
      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: _card()),
      );
      final size = tester.getSize(
        find.bySemanticsIdentifier('lazy-fasting-card'),
      );
      expect(size.height, greaterThanOrEqualTo(48));
      expect(size.width, greaterThanOrEqualTo(48));
    });

    testWidgets('survives a narrow screen with 200% text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: child!,
          ),
          home: _card(
            elapsed: const Duration(hours: 15, minutes: 55),
            target: const Duration(hours: 16),
          ),
        ),
      );
      expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps text and timer graphics at WCAG AA in both themes', (
      tester,
    ) async {
      for (final palette in [AppPalette.light, AppPalette.dark]) {
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            theme: buildAppTheme(palette),
            home: _card(),
          ),
        );
        // MaterialApp cross-fades theme changes, so let the new theme land.
        await tester.pumpAndSettle();
        final value = tester.widget<Text>(find.text('10h 0m remaining'));
        expect(value.style?.color, palette.textStrong);
        expect(
          _contrast(value.style!.color!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );

        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bar.color, palette.carbs);
        expect(bar.backgroundColor, palette.surfaceMuted);
        expect(
          _contrast(bar.color!, bar.backgroundColor!),
          greaterThanOrEqualTo(3.0),
        );

        final timer = tester.widget<Icon>(find.byIcon(Icons.timer_rounded));
        expect(timer.color, palette.carbs);
        expect(
          _contrast(timer.color!, palette.surface),
          greaterThanOrEqualTo(3.0),
        );

        final chevron = tester.widget<Icon>(find.byIcon(Icons.chevron_right));
        expect(chevron.color, palette.textMuted);
        expect(
          _contrast(chevron.color!, palette.surface),
          greaterThanOrEqualTo(3.0),
        );
      }
    });
  });

  group('LazyView fasting card', () {
    testWidgets('is hidden without both values and tappable with them', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: _lazyView()),
      );
      expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);

      // Only the elapsed time without the target is not enough to draw a card.
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _lazyView(
            fastingElapsed: const Duration(hours: 2),
            onOpenFasting: () {},
          ),
        ),
      );
      expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);

      var opened = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _lazyView(
            fastingElapsed: const Duration(hours: 2),
            fastingTarget: const Duration(hours: 16),
            onOpenFasting: () => opened++,
          ),
        ),
      );
      final card = find.bySemanticsIdentifier('lazy-fasting-card');
      expect(card, findsOneWidget);
      expect(find.text('14h 0m remaining'), findsOneWidget);
      await tester.tap(card);
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('LazyPage fasting card', () {
    late Directory docs;
    late _FakeFast fast;

    setUp(() {
      docs = Directory.systemTemp.createTempSync('lazy_fasting_card_test');
      _serveDocuments(docs);
      fast = _FakeFast(_session());
      locator.registerSingleton<GetUserUsecase>(_FakeUser());
      locator.registerSingleton<GetConfigUsecase>(_FakeConfig());
      locator.registerSingleton<GetWeightLogUsecase>(_FakeWeightLog());
      locator.registerSingleton<GetIntakeUsecase>(_EmptyIntake());
      locator.registerSingleton<GetActiveFastingSessionUseCase>(fast);
    });

    tearDown(() async {
      await locator.reset();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    testWidgets(
      'shows the active fast and hides it after the timer ends the session',
      (tester) async {
        tester.view.physicalSize = const Size(411, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        // 2h 10s elapsed out of 16h: the remainder rounds to "13h 59m" for the
        // next 50 seconds, so the label does not race the clock.
        fast.session = _session(
          elapsed: const Duration(hours: 2, seconds: 10),
          targetMinutes: 16 * 60,
        );

        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            routes: {
              'fasting': (_) => Scaffold(
                appBar: AppBar(),
                body: const Center(child: Text('timer-stub')),
              ),
            },
            home: const Scaffold(body: LazyPage()),
          ),
        );
        await _settleDiskIo(tester);

        expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsOneWidget);
        expect(find.text('Fasting timer'), findsOneWidget);
        expect(find.text('13h 59m remaining'), findsOneWidget);
        final bar = tester.widget<LinearProgressIndicator>(
          find.descendant(
            of: find.bySemanticsIdentifier('lazy-fasting-card'),
            matching: find.byType(LinearProgressIndicator),
          ),
        );
        expect(bar.value, closeTo((2 * 3600 + 10) / (16 * 3600), 0.002));

        await tester.tap(find.bySemanticsIdentifier('lazy-fasting-card'));
        await tester.pumpAndSettle();
        expect(find.text('timer-stub'), findsOneWidget);

        // The user ended the fast on the timer screen and came back.
        fast.session = null;
        await tester.tap(find.byType(BackButton));
        await tester.pumpAndSettle();
        await _settleDiskIo(tester);

        expect(find.byType(LazyView), findsOneWidget);
        expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('hides the card when there is no active session', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      fast.session = null;

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.byType(LazyView), findsOneWidget);
      expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides completed and cancelled sessions', (tester) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var pump = 0;
      for (final closed in [
        _session().copyWith(completedAt: DateTime.now()),
        _session().copyWith(cancelledAt: DateTime.now()),
      ]) {
        fast.session = closed;
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            home: Scaffold(body: LazyPage(key: ValueKey(pump++))),
          ),
        );
        await _settleDiskIo(tester);

        expect(find.byType(LazyView), findsOneWidget);
        expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('hides a session with no target or a reached one', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var pump = 0;
      for (final session in [
        // Target of zero minutes is not a fast worth a progress bar.
        _session(elapsed: const Duration(minutes: 10), targetMinutes: 0),
        // The target was reached while the app was closed; the timer closes it.
        _session(elapsed: const Duration(hours: 20), targetMinutes: 16 * 60),
      ]) {
        fast.session = session;
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            home: Scaffold(body: LazyPage(key: ValueKey(pump++))),
          ),
        );
        await _settleDiskIo(tester);

        expect(find.byType(LazyView), findsOneWidget);
        expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets('clamps a start time in the future to zero elapsed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      fast.session = _session(
        elapsed: const Duration(minutes: -10),
        targetMinutes: 16 * 60,
      );

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsOneWidget);
      expect(find.text('16h 0m remaining'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.descendant(
          of: find.bySemanticsIdentifier('lazy-fasting-card'),
          matching: find.byType(LinearProgressIndicator),
        ),
      );
      expect(bar.value, 0);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides the card when the fasting session cannot be read', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      fast.fail = true;

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.byType(LazyView), findsOneWidget);
      expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides the card when the fasting timer is not registered', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await locator.unregister<GetActiveFastingSessionUseCase>();

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.byType(LazyView), findsOneWidget);
      expect(find.bySemanticsIdentifier('lazy-fasting-card'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });
}

/// WCAG 2.x contrast ratio between two opaque colours.
double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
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
