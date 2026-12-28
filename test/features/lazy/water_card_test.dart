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
import 'package:opennutritracker/core/domain/entity/water_intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/home/presentation/bloc/home_bloc.dart';
import 'package:opennutritracker/features/home/presentation/widgets/log_water_dialog.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';
import 'package:opennutritracker/features/lazy/water_card.dart';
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
  _FakeConfig({
    this.goalMl = 2000,
    this.usesImperialFoodUnits = false,
    this.usesImperialUnits = false,
  });

  final int goalMl;
  final bool usesImperialFoodUnits;
  final bool usesImperialUnits;

  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    dayStartOffsetHours: 4,
    dailyWaterGoalMl: goalMl,
    usesImperialUnits: usesImperialUnits,
    usesImperialFoodUnits: usesImperialFoodUnits,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWater implements GetWaterIntakeUsecase {
  _FakeWater([List<int> ml = const []]) {
    for (final amount in ml) {
      entries.add(
        WaterIntakeEntity(
          id: 'w${entries.length}',
          dateTime: DateTime.now(),
          amountMl: amount,
        ),
      );
    }
  }

  final List<WaterIntakeEntity> entries = [];
  bool fail = false;
  int? lastOffset;

  @override
  Future<List<WaterIntakeEntity>> getTodayEntries({
    required int dayStartOffsetTotalMinutes,
  }) async {
    lastOffset = dayStartOffsetTotalMinutes;
    if (fail) throw StateError('water log is unreadable');
    return List<WaterIntakeEntity>.of(entries);
  }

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

/// HomeBloc, который только записывает воду в фейковый журнал — диалог воды
/// зовёт его при сохранении.
class _FakeHomeBloc implements HomeBloc {
  _FakeHomeBloc(this.water);

  final _FakeWater water;
  final List<int> added = [];

  @override
  Future<void> addWaterIntake(int amountMl) async {
    added.add(amountMl);
    if (amountMl <= 0) return;
    water.entries.add(
      WaterIntakeEntity(
        id: 'added-${water.entries.length}',
        dateTime: DateTime.now(),
        amountMl: amountMl,
      ),
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _card(
  int drunkMl,
  int goalMl, {
  bool imperial = false,
  VoidCallback? onAdd,
}) => Scaffold(
  body: Center(
    child: WaterCard(
      drunkMl: drunkMl,
      goalMl: goalMl,
      usesImperialUnits: imperial,
      onAdd: onAdd ?? () {},
    ),
  ),
);

Widget _lazyView({
  int? waterMl,
  int? waterGoalMl,
  VoidCallback? onLogWater,
  bool waterFailed = false,
  VoidCallback? onRetryWater,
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
    waterMl: waterMl,
    waterGoalMl: waterGoalMl,
    onLogWater: onLogWater,
    waterFailed: waterFailed,
    onRetryWater: onRetryWater,
  ),
);

void main() {
  group('waterProgress', () {
    test('is the share of the goal, clamped to 0..1', () {
      expect(waterProgress(0, 2000), 0);
      expect(waterProgress(500, 2000), 0.25);
      expect(waterProgress(2000, 2000), 1);
      expect(waterProgress(3000, 2000), 1);
    });

    test('is 0 for a zero, negative or missing goal', () {
      expect(waterProgress(500, 0), 0);
      expect(waterProgress(500, -100), 0);
      expect(waterProgress(-10, 2000), lessThanOrEqualTo(0));
    });
  });

  group('WaterCard', () {
    testWidgets('shows the English title, amount and progress', (tester) async {
      var taps = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(750, 2000, onAdd: () => taps++),
        ),
      );
      expect(find.text('Water'), findsOneWidget);
      expect(find.text('750 / 2000 ml'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, closeTo(0.375, 1e-9));
      expect(find.byIcon(Icons.water_drop_rounded), findsOneWidget);

      final card = find.bySemanticsIdentifier('lazy-water-card');
      expect(card, findsOneWidget);
      await tester.tap(card);
      expect(taps, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('speaks Russian and converts imperial units', (tester) async {
      await tester.pumpWidget(
        lazyApp(locale: const Locale('ru'), home: _card(750, 2000)),
      );
      expect(find.text('Вода'), findsOneWidget);
      expect(find.text('750 / 2000 мл'), findsOneWidget);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(750, 2000, imperial: true),
        ),
      );
      // 750 ml = 25.36 fl.oz -> 25; 2000 ml = 67.63 fl.oz -> 68.
      expect(find.text('25 / 68 fl.oz'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows an empty day as zero with a full-size tap target', (
      tester,
    ) async {
      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: _card(0, 2000)),
      );
      expect(find.text('0 / 2000 ml'), findsOneWidget);
      final bar = tester.widget<LinearProgressIndicator>(
        find.byType(LinearProgressIndicator),
      );
      expect(bar.value, 0);
      final size = tester.getSize(
        find.bySemanticsIdentifier('lazy-water-card'),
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
          home: _card(1750, 2000, imperial: true),
        ),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('keeps text and water graphics at WCAG AA in both themes', (
      tester,
    ) async {
      for (final palette in [AppPalette.light, AppPalette.dark]) {
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            theme: buildAppTheme(palette),
            home: _card(750, 2000),
          ),
        );
        // MaterialApp cross-fades theme changes, so let the new theme land.
        await tester.pumpAndSettle();
        final value = tester.widget<Text>(find.text('750 / 2000 ml'));
        expect(value.style?.color, palette.textStrong);
        expect(
          _contrast(value.style!.color!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );

        final bar = tester.widget<LinearProgressIndicator>(
          find.byType(LinearProgressIndicator),
        );
        expect(bar.color, palette.protein);
        expect(bar.backgroundColor, palette.surfaceMuted);
        expect(
          _contrast(bar.color!, bar.backgroundColor!),
          greaterThanOrEqualTo(3.0),
        );

        final drop = tester.widget<Icon>(find.byIcon(Icons.water_drop_rounded));
        expect(drop.color, palette.protein);
        expect(
          _contrast(drop.color!, palette.surface),
          greaterThanOrEqualTo(3.0),
        );
      }
    });
  });

  group('WaterErrorCard', () {
    Widget errorCard(VoidCallback onRetry) => Scaffold(
      body: Center(child: WaterErrorCard(onRetry: onRetry)),
    );

    testWidgets('explains the failure, speaks English and retries', (
      tester,
    ) async {
      var retries = 0;
      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: errorCard(() => retries++)),
      );
      expect(find.bySemanticsIdentifier('lazy-water-error'), findsOneWidget);
      expect(find.text('Water'), findsOneWidget);
      expect(find.text("Could not load today's water."), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('lazy-water-retry'));
      expect(retries, 1);
      expect(
        tester.getSize(find.bySemanticsIdentifier('lazy-water-retry')).height,
        greaterThanOrEqualTo(48),
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('speaks Russian', (tester) async {
      await tester.pumpWidget(
        lazyApp(locale: const Locale('ru'), home: errorCard(() {})),
      );
      expect(find.text('Вода'), findsOneWidget);
      expect(
        find.text('Не удалось загрузить воду за сегодня.'),
        findsOneWidget,
      );
      expect(find.text('Повторить'), findsOneWidget);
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
          home: errorCard(() {}),
        ),
      );
      expect(find.bySemanticsIdentifier('lazy-water-error'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('LazyView water card', () {
    testWidgets('is hidden without water values and tappable with them', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: _lazyView()),
      );
      expect(find.bySemanticsIdentifier('lazy-water-card'), findsNothing);

      var opened = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _lazyView(
            waterMl: 500,
            waterGoalMl: 2000,
            onLogWater: () => opened++,
          ),
        ),
      );
      final card = find.bySemanticsIdentifier('lazy-water-card');
      expect(card, findsOneWidget);
      expect(find.text('500 / 2000 ml'), findsOneWidget);
      await tester.tap(card);
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the retry card instead when water failed', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      var retried = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _lazyView(waterFailed: true, onRetryWater: () => retried++),
        ),
      );
      expect(find.bySemanticsIdentifier('lazy-water-card'), findsNothing);
      expect(find.bySemanticsIdentifier('lazy-water-error'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier('lazy-water-retry'));
      expect(retried, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('LazyPage water card', () {
    late Directory docs;
    late _FakeWater water;

    setUp(() {
      docs = Directory.systemTemp.createTempSync('lazy_water_card_test');
      _serveDocuments(docs);
      water = _FakeWater([400, 600]);
      locator.registerSingleton<GetUserUsecase>(_FakeUser());
      locator.registerSingleton<GetConfigUsecase>(_FakeConfig(goalMl: 2000));
      locator.registerSingleton<GetWeightLogUsecase>(_FakeWeightLog());
      locator.registerSingleton<GetIntakeUsecase>(_EmptyIntake());
      locator.registerSingleton<GetWaterIntakeUsecase>(water);
      locator.registerSingleton<HomeBloc>(_FakeHomeBloc(water));
    });

    tearDown(() async {
      await locator.reset();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    testWidgets('shows today water against the goal and reads the day offset', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.bySemanticsIdentifier('lazy-water-card'), findsOneWidget);
      expect(find.text('Water'), findsOneWidget);
      expect(find.text('1000 / 2000 ml'), findsOneWidget);
      expect(water.lastOffset, 4 * 60);
      expect(tester.takeException(), isNull);
    });

    testWidgets('logs water through the dialog and refreshes the card', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);
      expect(find.text('1000 / 2000 ml'), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('lazy-water-card'));
      await tester.pumpAndSettle();
      expect(find.byType(LogWaterDialog), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier('log-water-save'));
      await tester.pumpAndSettle();
      await _settleDiskIo(tester);

      final home = locator<HomeBloc>() as _FakeHomeBloc;
      expect(home.added, [LogWaterDialog.sliderDefaultMl]);
      expect(find.byType(LogWaterDialog), findsNothing);
      expect(find.text('1250 / 2000 ml'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'shows a retry card when the water log is unreadable and recovers',
      (tester) async {
        tester.view.physicalSize = const Size(411, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        water.fail = true;

        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            home: const Scaffold(body: LazyPage()),
          ),
        );
        await _settleDiskIo(tester);

        expect(find.byType(LazyView), findsOneWidget);
        expect(find.bySemanticsIdentifier('lazy-water-card'), findsNothing);
        expect(find.bySemanticsIdentifier('lazy-water-error'), findsOneWidget);
        expect(find.text("Could not load today's water."), findsOneWidget);

        water.fail = false;
        await tester.tap(find.bySemanticsIdentifier('lazy-water-retry'));
        await _settleDiskIo(tester);

        expect(find.bySemanticsIdentifier('lazy-water-error'), findsNothing);
        expect(find.bySemanticsIdentifier('lazy-water-card'), findsOneWidget);
        expect(find.text('1000 / 2000 ml'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('hides the card when water is not available at all', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await locator.unregister<GetWaterIntakeUsecase>();

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.byType(LazyView), findsOneWidget);
      expect(find.bySemanticsIdentifier('lazy-water-card'), findsNothing);
      expect(find.bySemanticsIdentifier('lazy-water-error'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('follows the food unit preference like the home chip', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await locator.unregister<GetConfigUsecase>();
      locator.registerSingleton<GetConfigUsecase>(
        _FakeConfig(goalMl: 2000, usesImperialFoodUnits: true),
      );

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      // 1000 ml = 33.81 fl.oz -> 34; 2000 ml = 67.63 fl.oz -> 68.
      expect(find.text('34 / 68 fl.oz'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('ignores the legacy unit switch when food units are metric', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await locator.unregister<GetConfigUsecase>();
      locator.registerSingleton<GetConfigUsecase>(
        _FakeConfig(goalMl: 2000, usesImperialUnits: true),
      );

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.text('1000 / 2000 ml'), findsOneWidget);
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
