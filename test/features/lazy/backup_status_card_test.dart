import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_service.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/features/lazy/backup_status.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';
import 'package:opennutritracker/features/lazy/week_summary.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/scheduled_backup_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

import 'l10n_harness.dart';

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

class _FakeWeightLog implements GetWeightLogUsecase {
  final List<WeightLogEntity> entries = [];

  @override
  Future<List<WeightLogEntity>> getAllEntries() async =>
      List<WeightLogEntity>.of(entries);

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

/// Хранилище состояния копии в памяти; [fail] имитирует недоступный диск.
class _FakeStore extends BackupScheduleStore {
  _FakeStore(this.schedule);

  BackupSchedule? schedule;
  bool fail = false;

  @override
  Future<BackupSchedule> read() async {
    if (fail) throw StateError('schedule is unreadable');
    return schedule ?? const BackupSchedule();
  }
}

/// Экрану настроек копии достаточно прочитать состояние: сервис и папка при
/// открытии не вызываются.
class _UnusedService implements ScheduledBackupService {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _UnusedDestination implements BackupDestination {
  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

BackupSchedule _enabled({String? lastErrorCode, DateTime? lastSuccessAt}) =>
    BackupSchedule(
      enabled: true,
      enabledAt: DateTime.utc(2026, 12, 1),
      destinationKind: 'fake',
      destinationId: 'folder-id',
      destinationLabel: 'Backups',
      lastErrorCode: lastErrorCode,
      lastSuccessAt: lastSuccessAt,
    );

Widget _card(BackupCardModel model, {VoidCallback? onOpen}) => Scaffold(
  body: Center(
    child: BackupStatusCard(model: model, onOpen: onOpen ?? () {}),
  ),
);

Widget _lazyView({BackupCardModel? backup, VoidCallback? onOpenBackup}) =>
    Scaffold(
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
        backup: backup,
        onOpenBackup: onOpenBackup,
      ),
    );

void main() {
  group('BackupCardModel.fromSchedule', () {
    test('returns null when the schedule could not be read', () {
      expect(BackupCardModel.fromSchedule(null, hasData: true), isNull);
    });

    test('hides the card when backups are off and there is no data', () {
      expect(
        BackupCardModel.fromSchedule(const BackupSchedule(), hasData: false),
        isNull,
      );
    });

    test('suggests setting up backups when off and there is data', () {
      final model = BackupCardModel.fromSchedule(
        const BackupSchedule(),
        hasData: true,
      );
      expect(model?.state, BackupCardState.off);
      expect(model?.failure, isNull);
    });

    test('does not nag after the user turned backups off', () {
      final schedule = BackupSchedule(
        enabled: false,
        enabledAt: DateTime.utc(2026, 12, 1),
      );
      expect(BackupCardModel.fromSchedule(schedule, hasData: true), isNull);
    });

    test('shows pending when enabled but no copy was made yet', () {
      final model = BackupCardModel.fromSchedule(_enabled(), hasData: false);
      expect(model?.state, BackupCardState.pending);
      expect(model?.lastSuccessAt, isNull);
    });

    test('shows the last failure code and maps unknown codes', () {
      final known = BackupCardModel.fromSchedule(
        _enabled(lastErrorCode: 'permissionLost'),
        hasData: false,
      );
      expect(known?.state, BackupCardState.failed);
      expect(known?.failure, BackupFailureCode.permissionLost);

      final storageFull = BackupCardModel.fromSchedule(
        _enabled(lastErrorCode: 'storageFull'),
        hasData: false,
      );
      expect(storageFull?.failure, BackupFailureCode.storageFull);

      final unknown = BackupCardModel.fromSchedule(
        _enabled(lastErrorCode: 'bogus'),
        hasData: false,
      );
      expect(unknown?.state, BackupCardState.failed);
      expect(unknown?.failure, BackupFailureCode.writeFailed);
    });

    test('a fresh failure wins over the last successful copy', () {
      final model = BackupCardModel.fromSchedule(
        _enabled(
          lastErrorCode: 'folderMissing',
          lastSuccessAt: DateTime.utc(2026, 12, 20, 9),
        ),
        hasData: false,
      );
      expect(model?.state, BackupCardState.failed);
      expect(model?.failure, BackupFailureCode.folderMissing);
    });

    test('shows ok with the date of the last copy', () {
      final last = DateTime.utc(2026, 12, 20, 9);
      final model = BackupCardModel.fromSchedule(
        _enabled(lastSuccessAt: last),
        hasData: false,
      );
      expect(model?.state, BackupCardState.ok);
      expect(model?.lastSuccessAt, last);
      expect(model?.failure, isNull);
    });
  });

  group('BackupFailureCode.ofStored', () {
    test('round-trips every stored failure code', () {
      for (final code in BackupFailureCode.values) {
        expect(BackupFailureCode.ofStored(code.name), code);
      }
    });

    test('maps an unknown stored code to writeFailed', () {
      expect(
        BackupFailureCode.ofStored('bogus'),
        BackupFailureCode.writeFailed,
      );
      expect(BackupFailureCode.ofStored(''), BackupFailureCode.writeFailed);
      expect(
        BackupFailureCode.ofStored('permissionlosT'),
        BackupFailureCode.writeFailed,
      );
    });
  });

  group('scheduledBackupErrorText', () {
    test('maps each failure code to its message in English and Russian', () {
      final en = lookupS(const Locale('en'));
      final ru = lookupS(const Locale('ru'));

      expect(
        scheduledBackupErrorText(en, BackupFailureCode.permissionLost),
        en.scheduledBackupErrorPermissionLost,
      );
      expect(
        scheduledBackupErrorText(en, BackupFailureCode.folderMissing),
        en.scheduledBackupErrorFolderMissing,
      );
      expect(
        scheduledBackupErrorText(en, BackupFailureCode.storageFull),
        en.scheduledBackupErrorStorageFull,
      );
      expect(
        scheduledBackupErrorText(en, BackupFailureCode.scheduleFailed),
        en.scheduledBackupErrorScheduleFailed,
      );
      expect(
        scheduledBackupErrorText(ru, BackupFailureCode.permissionLost),
        ru.scheduledBackupErrorPermissionLost,
      );
      expect(
        scheduledBackupErrorText(ru, BackupFailureCode.folderMissing),
        ru.scheduledBackupErrorFolderMissing,
      );
      expect(
        scheduledBackupErrorText(ru, BackupFailureCode.storageFull),
        ru.scheduledBackupErrorStorageFull,
      );
      expect(
        scheduledBackupErrorText(ru, BackupFailureCode.scheduleFailed),
        ru.scheduledBackupErrorScheduleFailed,
      );
      for (final generic in [
        BackupFailureCode.writeFailed,
        BackupFailureCode.archiveFailed,
        BackupFailureCode.noProfile,
        null,
      ]) {
        expect(
          scheduledBackupErrorText(en, generic),
          en.scheduledBackupErrorGeneric,
        );
        expect(
          scheduledBackupErrorText(ru, generic),
          ru.scheduledBackupErrorGeneric,
        );
      }
    });
  });

  group('BackupStatusCard', () {
    testWidgets('renders all four states in English', (tester) async {
      final onOpen = <int>[];
      var taps = 0;

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(
            const BackupCardModel(BackupCardState.off),
            onOpen: () => taps++,
          ),
        ),
      );
      expect(find.text('Scheduled backup'), findsOneWidget);
      expect(
        find.text('Not set up: your records live only on this phone.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.backup_outlined), findsOneWidget);
      final card = find.bySemanticsIdentifier('lazy-backup-status');
      expect(card, findsOneWidget);
      await tester.tap(card);
      expect(taps, 1);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(
            const BackupCardModel(BackupCardState.pending),
            onOpen: () => onOpen.add(1),
          ),
        ),
      );
      expect(find.text('No copies yet'), findsOneWidget);
      expect(find.byIcon(Icons.schedule_send_outlined), findsOneWidget);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(
            const BackupCardModel(
              BackupCardState.failed,
              failure: BackupFailureCode.folderMissing,
            ),
          ),
        ),
      );
      expect(
        find.text('The folder is no longer available. Choose another one.'),
        findsOneWidget,
      );
      expect(find.byIcon(Icons.error_outline_rounded), findsOneWidget);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(
            BackupCardModel(
              BackupCardState.ok,
              lastSuccessAt: DateTime(2026, 12, 20, 9),
            ),
          ),
        ),
      );
      expect(find.textContaining('Last copy: '), findsOneWidget);
      expect(find.byIcon(Icons.cloud_done_outlined), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('renders Russian strings', (tester) async {
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: _card(const BackupCardModel(BackupCardState.off)),
        ),
      );
      expect(find.text('Копия по расписанию'), findsOneWidget);
      expect(
        find.text('Не настроена: записи живут только в этом телефоне.'),
        findsOneWidget,
      );

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: _card(
            const BackupCardModel(
              BackupCardState.failed,
              failure: BackupFailureCode.storageFull,
            ),
          ),
        ),
      );
      expect(
        find.text('Недостаточно места для сохранения копии.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('survives a narrow screen with 200% text', (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final model in [
        const BackupCardModel(BackupCardState.off),
        const BackupCardModel(BackupCardState.pending),
        const BackupCardModel(
          BackupCardState.failed,
          failure: BackupFailureCode.permissionLost,
        ),
        BackupCardModel(
          BackupCardState.ok,
          lastSuccessAt: DateTime(2026, 12, 20, 9),
        ),
      ]) {
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('ru'),
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: _card(model),
          ),
        );
        expect(tester.takeException(), isNull);
      }
    });

    testWidgets(
      'paints a failure in the error color and falls back to the generic message',
      (tester) async {
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            home: _card(const BackupCardModel(BackupCardState.failed)),
          ),
        );
        final scheme = Theme.of(
          tester.element(find.byType(BackupStatusCard)),
        ).colorScheme;
        final icon = tester.widget<Icon>(
          find.byIcon(Icons.error_outline_rounded),
        );
        expect(icon.color, scheme.error);
        final message = tester.widget<Text>(
          find.text('Could not save the copy. Check the folder and try again.'),
        );
        expect(message.style?.color, scheme.error);

        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            home: _card(const BackupCardModel(BackupCardState.pending)),
          ),
        );
        final pendingScheme = Theme.of(
          tester.element(find.byType(BackupStatusCard)),
        ).colorScheme;
        final pendingIcon = tester.widget<Icon>(
          find.byIcon(Icons.schedule_send_outlined),
        );
        expect(pendingIcon.color, pendingScheme.primary);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('the whole card is a tap target at least 48dp tall', (
      tester,
    ) async {
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(const BackupCardModel(BackupCardState.off)),
        ),
      );
      final size = tester.getSize(
        find.bySemanticsIdentifier('lazy-backup-status'),
      );
      expect(size.height, greaterThanOrEqualTo(48));
      expect(tester.takeException(), isNull);
    });
  });

  group('LazyView', () {
    testWidgets('shows the backup card only when a model is given', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: _lazyView()),
      );
      expect(find.bySemanticsIdentifier('lazy-backup-status'), findsNothing);

      var opened = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _lazyView(
            backup: const BackupCardModel(BackupCardState.pending),
            onOpenBackup: () => opened++,
          ),
        ),
      );
      final card = find.bySemanticsIdentifier('lazy-backup-status');
      expect(card, findsOneWidget);
      await tester.tap(card);
      expect(opened, 1);
      expect(tester.takeException(), isNull);
    });
  });

  group('LazyPage backup card', () {
    late Directory docs;
    late _FakeWeightLog weightLog;
    late _FakeStore store;

    setUp(() {
      docs = Directory.systemTemp.createTempSync('lazy_backup_card_test');
      _serveDocuments(docs);
      weightLog = _FakeWeightLog();
      store = _FakeStore(
        _enabled(lastSuccessAt: DateTime.utc(2026, 12, 20, 9)),
      );
      locator.registerSingleton<GetUserUsecase>(_NoProfileUser());
      locator.registerSingleton<GetConfigUsecase>(_NoProfileConfig());
      locator.registerSingleton<GetWeightLogUsecase>(weightLog);
      locator.registerSingleton<GetIntakeUsecase>(_EmptyIntake());
      locator.registerSingleton<BackupScheduleStore>(store);
      locator.registerSingleton<ScheduledBackupService>(_UnusedService());
      locator.registerSingleton<BackupDestination>(_UnusedDestination());
    });

    tearDown(() async {
      await locator.reset();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    testWidgets('shows the last copy date on the Lazy tab', (tester) async {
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

      final card = find.bySemanticsIdentifier('lazy-backup-status');
      expect(card, findsOneWidget);
      expect(find.textContaining('Last copy: '), findsOneWidget);
      expect(find.text('Scheduled backup'), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('hides the card when there is no data and backups are off', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      store.schedule = const BackupSchedule();

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.byType(LazyView), findsOneWidget);
      expect(find.bySemanticsIdentifier('lazy-backup-status'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('suggests backups on the Lazy tab when there is data', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      store.schedule = const BackupSchedule();
      weightLog.entries.add(
        WeightLogEntity(date: DateTime.now(), weightKg: 80),
      );

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.bySemanticsIdentifier('lazy-backup-status'), findsOneWidget);
      expect(
        find.text('Not set up: your records live only on this phone.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'keeps the Lazy tab working when the backup state is unreadable',
      (tester) async {
        tester.view.physicalSize = const Size(411, 3000);
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        store.fail = true;

        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            home: const Scaffold(body: LazyPage()),
          ),
        );
        await _settleDiskIo(tester);

        expect(find.byType(LazyView), findsOneWidget);
        expect(find.bySemanticsIdentifier('lazy-backup-status'), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('tapping the card opens the backup settings screen', (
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

      await tester.tap(find.bySemanticsIdentifier('lazy-backup-status'));
      await _settleDiskIo(tester);

      expect(find.byType(ScheduledBackupScreen), findsOneWidget);
      expect(
        find.descendant(
          of: find.byType(AppBar),
          matching: find.text('Scheduled backup'),
        ),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets(
      'reloads the backup state after returning from the settings screen',
      (tester) async {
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
        expect(find.textContaining('Last copy: '), findsOneWidget);

        await tester.tap(find.bySemanticsIdentifier('lazy-backup-status'));
        await _settleDiskIo(tester);
        expect(find.byType(ScheduledBackupScreen), findsOneWidget);

        // The backup settings screen saved a new state while it was open.
        store.schedule = _enabled();

        await tester.tap(find.byType(BackButton));
        await _settleDiskIo(tester, cycles: 12);

        expect(find.byType(ScheduledBackupScreen), findsNothing);
        expect(find.text('No copies yet'), findsOneWidget);
        expect(find.textContaining('Last copy: '), findsNothing);
        expect(tester.takeException(), isNull);
      },
    );

    testWidgets('a photo diary entry counts as data for the backup hint', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      store.schedule = const BackupSchedule();
      final photoDir = Directory(
        '${docs.path}${Platform.pathSeparator}photo_diary',
      )..createSync();
      File(
        '${photoDir.path}${Platform.pathSeparator}'
        '${DateTime.now().millisecondsSinceEpoch}.jpg',
      ).writeAsBytesSync([1, 2, 3]);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.bySemanticsIdentifier('lazy-backup-status'), findsOneWidget);
      expect(
        find.text('Not set up: your records live only on this phone.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });

    testWidgets('a chosen weekly habit counts as data for the backup hint', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(411, 3000);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      store.schedule = const BackupSchedule();
      File(
        '${docs.path}${Platform.pathSeparator}${LazyData.settingsFile}',
      ).writeAsStringSync('{"habit":{"id":"walk"}}');

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: const Scaffold(body: LazyPage()),
        ),
      );
      await _settleDiskIo(tester);

      expect(find.bySemanticsIdentifier('lazy-backup-status'), findsOneWidget);
      expect(
        find.text('Not set up: your records live only on this phone.'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    });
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
