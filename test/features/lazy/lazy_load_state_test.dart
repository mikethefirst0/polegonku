import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_type_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_entity.dart';
import 'package:opennutritracker/features/add_meal/domain/entity/meal_nutriments_entity.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';

import 'l10n_harness.dart';

/// Профиль в этих тестах не заполнен: прогноз по цели вкладке не нужен.
class _NoProfileUser implements GetUserUsecase {
  @override
  Future<UserEntity> getUserData() async =>
      throw StateError('no profile in tests');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _NoProfileConfig implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      throw StateError('no config in tests');

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Профиль с целью по весу; первый ответ можно придержать [gate], чтобы
/// проверить отбрасывание устаревшей цели после более свежей загрузки.
class _GatedProfileUser implements GetUserUsecase {
  _GatedProfileUser(this.targetKg);

  double? targetKg;
  Completer<void>? gate;
  int calls = 0;

  @override
  Future<UserEntity> getUserData() async {
    calls++;
    final snapshot = targetKg;
    final hold = gate;
    if (calls == 1 && hold != null) await hold.future;
    return UserEntity(
      birthday: DateTime(1990, 1, 1),
      heightCM: 170,
      weightKG: 90,
      gender: UserGenderEntity.male,
      goal: UserWeightGoalEntity.loseWeight,
      pal: UserPALEntity.sedentary,
      targetWeightKg: snapshot,
    );
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Конфиг по умолчанию: метрические единицы.
class _RealConfig implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async =>
      ConfigEntity(true, true, false, AppThemeEntity.system);

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Приём пищи с одним продуктом: 100 г напитка по 500 ккал/100 г.
IntakeEntity _juiceIntake(DateTime at) => IntakeEntity(
  id: 'juice',
  unit: 'g',
  amount: 100,
  type: IntakeTypeEntity.breakfast,
  dateTime: at,
  meal: const MealEntity(
    code: 'orange-juice',
    name: 'Orange juice',
    url: null,
    mealQuantity: null,
    mealUnit: null,
    servingQuantity: null,
    servingUnit: null,
    servingSize: null,
    nutriments: MealNutrimentsEntity(
      energyKcal100: 500,
      carbohydrates100: null,
      fat100: null,
      proteins100: null,
      sugars100: null,
      saturatedFat100: null,
      fiber100: null,
    ),
    source: MealSourceEntity.custom,
  ),
);

/// Журнал веса: первый запрос можно придержать [gate], чтобы проверить
/// отбрасывание устаревшего ответа; [fail] имитирует ошибку чтения.
class _FakeWeightLog implements GetWeightLogUsecase {
  _FakeWeightLog();

  final List<WeightLogEntity> entries = [];
  Completer<void>? gate;
  bool fail = false;
  int calls = 0;

  @override
  Future<List<WeightLogEntity>> getAllEntries() async {
    calls++;
    final snapshot = List<WeightLogEntity>.of(entries);
    final hold = gate;
    if (calls == 1 && hold != null) await hold.future;
    if (fail) throw StateError('weight log is unreadable');
    return snapshot;
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Дневник еды: считает, сколько запросов стартовало, и умеет придержать их
/// все до [gate]; [answers] — что вернуть, [fail] имитирует ошибку чтения.
class _FakeIntake implements GetIntakeUsecase {
  _FakeIntake();

  Completer<void>? gate;
  List<IntakeEntity> answers = const [];
  bool fail = false;
  int started = 0;

  Future<List<IntakeEntity>> _answer() async {
    started++;
    final hold = gate;
    if (hold != null) await hold.future;
    if (fail) throw StateError('intake diary is unreadable');
    return answers;
  }

  @override
  Future<List<IntakeEntity>> getBreakfastIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) => _answer();

  @override
  Future<List<IntakeEntity>> getLunchIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) => _answer();

  @override
  Future<List<IntakeEntity>> getDinnerIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) => _answer();

  @override
  Future<List<IntakeEntity>> getSnackIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) => _answer();

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  late Directory docs;
  late _FakeWeightLog weightLog;
  late _FakeIntake intake;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('lazy_load_state_test');
    _serveDocuments(docs);
    weightLog = _FakeWeightLog();
    intake = _FakeIntake();
    locator.registerSingleton<GetUserUsecase>(_NoProfileUser());
    locator.registerSingleton<GetConfigUsecase>(_NoProfileConfig());
    locator.registerSingleton<GetWeightLogUsecase>(weightLog);
    locator.registerSingleton<GetIntakeUsecase>(intake);
  });

  tearDown(() async {
    await locator.reset();
    // Придерживаемые ответы отпускаем, чтобы не оставлять висящих ожиданий.
    if (weightLog.gate case final g? when !g.isCompleted) g.complete();
    if (intake.gate case final g? when !g.isCompleted) g.complete();
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  testWidgets('lazy tab shows a labeled spinner while it loads', (
    tester,
  ) async {
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    // Первый кадр: данные ещё читаются с диска, поэтому вместо пустых карточек
    // с нулями показываем индикатор загрузки.
    expect(find.byType(LazyView), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    final loading = find.bySemanticsIdentifier('lazy-loading');
    expect(loading, findsOneWidget);
    expect(tester.getSemantics(loading).label, contains('Loading'));
    await _settleDiskIo(tester);
    expect(find.bySemanticsIdentifier('lazy-loading'), findsNothing);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.byType(LazyView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lazy tab starts all intake queries at once', (tester) async {
    intake.gate = Completer<void>();
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    await _settleDiskIo(tester);
    // 7 дней × 4 приёма стартуют параллельно, а не по очереди: к этому моменту
    // ни один запрос ещё не ответил, но стартовали все 28.
    expect(find.byType(LazyView), findsOneWidget);
    expect(intake.started, 28);
    intake.gate!.complete();
    await _settleDiskIo(tester);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lazy tab drops the result of a stale load', (tester) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    weightLog.gate = Completer<void>();
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    await _settleDiskIo(tester);
    // Первая загрузка уже показала вкладку, но её чтение веса ещё висит.
    expect(find.byType(LazyView), findsOneWidget);
    expect(find.text("Log weight"), findsOneWidget);
    // Данные изменились: вес за сегодня записан — запускается вторая загрузка.
    weightLog.entries.add(WeightLogEntity(date: DateTime.now(), weightKg: 80));
    LazyData.notifyChanged();
    await tester.pump();
    // Повторная загрузка идёт поверх показанной вкладки: спиннер только при
    // первой загрузке.
    expect(find.bySemanticsIdentifier('lazy-loading'), findsNothing);
    expect(find.byType(LazyView), findsOneWidget);
    await _settleDiskIo(tester);
    expect(find.text("Change today's weight"), findsOneWidget);
    // Первая загрузка наконец ответила пустым журналом — её результат
    // устарел и не должен стереть свежий.
    weightLog.gate!.complete();
    await _settleDiskIo(tester);
    expect(find.text("Change today's weight"), findsOneWidget);
    expect(find.text('Log weight'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lazy tab drops a stale profile once a newer load has one', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final user = _GatedProfileUser(70)..gate = Completer<void>();
    addTearDown(() {
      if (user.gate case final g? when !g.isCompleted) g.complete();
    });
    await locator.unregister<GetUserUsecase>();
    locator.registerSingleton<GetUserUsecase>(user);
    await locator.unregister<GetConfigUsecase>();
    locator.registerSingleton<GetConfigUsecase>(_RealConfig());
    weightLog.entries.add(WeightLogEntity(date: DateTime.now(), weightKg: 90));
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    await _settleDiskIo(tester);
    // Первая загрузка уже показала вкладку, но её профиль (цель 70 кг) висит.
    expect(find.byType(LazyView), findsOneWidget);
    expect(find.textContaining('goal of'), findsNothing);
    // Пользователь обновил цель: вторая загрузка получает свежий профиль.
    user.targetKg = 82;
    LazyData.notifyChanged();
    await _settleDiskIo(tester);
    expect(find.textContaining('goal of 82.0 kg'), findsOneWidget);
    // Первая загрузка наконец ответила старым профилем — он устарел и не
    // должен перезаписать свежую цель.
    user.gate!.complete();
    await _settleDiskIo(tester);
    expect(find.textContaining('goal of 82.0 kg'), findsOneWidget);
    expect(find.textContaining('goal of 70.0 kg'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lazy tab shows top calorie sources read from intakes', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 3000);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    intake.answers = [_juiceIntake(DateTime.now())];
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    await _settleDiskIo(tester);
    expect(find.text("Where it's easiest to save"), findsOneWidget);
    expect(find.textContaining('Orange juice'), findsOneWidget);
    expect(
      find.textContaining('A whole fruit instead of juice'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('lazy tab still opens when weight and intake reads fail', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(411, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    weightLog.fail = true;
    intake.fail = true;
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    await _settleDiskIo(tester);
    // Ошибка аналитики и журнала веса не мешает вкладке: пустой тренд и ни
    // одного источника калорий.
    expect(find.byType(LazyView), findsOneWidget);
    expect(
      find.textContaining('Weigh yourself in the morning'),
      findsOneWidget,
    );
    expect(find.text("Where it's easiest to save"), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('lazy tab skips photos when the photo diary is unreadable', (
    tester,
  ) async {
    // На месте папки фотодневника лежит файл: список фото не прочитать.
    File(
      '${docs.path}${Platform.pathSeparator}photo_diary',
    ).writeAsStringSync('not a directory');
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('en'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    await _settleDiskIo(tester);
    expect(find.byType(LazyView), findsOneWidget);
    expect(
      find.text('One photo per meal. No counting needed.'),
      findsOneWidget,
    );
    expect(tester.takeException(), isNull);
  });

  testWidgets('loading spinner label follows the locale', (tester) async {
    await tester.pumpWidget(
      lazyApp(
        locale: const Locale('ru'),
        home: const Scaffold(body: LazyPage()),
      ),
    );
    final loading = find.bySemanticsIdentifier('lazy-loading');
    expect(loading, findsOneWidget);
    expect(tester.getSemantics(loading).label, contains('Загружаем'));
    await _settleDiskIo(tester);
    expect(find.bySemanticsIdentifier('lazy-loading'), findsNothing);
    expect(find.byType(LazyView), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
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
