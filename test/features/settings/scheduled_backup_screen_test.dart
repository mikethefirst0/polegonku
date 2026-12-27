import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_controller.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_service.dart';
import 'package:opennutritracker/features/settings/presentation/widgets/scheduled_backup_screen.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../helpers/test_l10n.dart';

class _MemoryStore implements BackupScheduleStore {
  BackupSchedule state = const BackupSchedule();

  @override
  Future<Directory> documentsDirectory() async => Directory('');

  @override
  Future<File> stateFile() async => File('');

  @override
  Future<File> lockFile() async => File('');

  @override
  Future<BackupSchedule> read() async => state;

  @override
  Future<void> write(BackupSchedule schedule) async {
    state = schedule;
  }

  @override
  Future<void> clear() async {
    state = const BackupSchedule();
  }

  @override
  Future<void> removeLockFile() async {}
}

class _ScreenDestination implements BackupDestination {
  BackupFolderRef? pickResult;
  Object? pickError;
  int pickCalls = 0;

  @override
  String get kind => 'fake';

  @override
  Future<BackupFolderRef?> pickFolder() async {
    pickCalls++;
    if (pickError != null) throw pickError!;
    return pickResult;
  }

  @override
  Future<BackupFolderRef> checkFolder(BackupFolderRef folder) async => folder;

  @override
  Future<List<String>> listOwnFiles(BackupFolderRef folder) async => const [];

  @override
  Future<void> writeArchive({
    required BackupFolderRef folder,
    required File source,
    required String fileName,
  }) async {}

  @override
  Future<void> deleteFile(BackupFolderRef folder, String fileName) async {}
}

class _FakeService implements ScheduledBackupService {
  _FakeService(this.store, this.destination, this.clock);

  final _MemoryStore store;
  final _ScreenDestination destination;
  final DateTime clock;

  Object? enableError;
  final enableCalls = <BackupFolderRef>[];
  int runNowCallCount = 0;
  int disableCallCount = 0;
  Completer<void>? runNowGate;
  final runNowOutcomes = <BackupRunResult>[];

  @override
  Future<BackupSchedule> enable(BackupFolderRef destination) async {
    enableCalls.add(destination);
    if (enableError != null) throw enableError!;
    final next = BackupSchedule(
      enabled: true,
      enabledAt: clock,
      destinationKind: destination.kind,
      destinationId: destination.id,
      destinationLabel: destination.label,
    );
    await store.write(next);
    return next;
  }

  @override
  Future<BackupSchedule> disable() async {
    disableCallCount++;
    final next = (await store.read()).copyWith(enabled: false);
    await store.write(next);
    return next;
  }

  @override
  Future<BackupRunResult> runNow() async {
    runNowCallCount++;
    final gate = runNowGate;
    if (gate != null) await gate.future;
    if (runNowOutcomes.isNotEmpty) {
      final result = runNowOutcomes.removeAt(0);
      await store.write(result.schedule);
      return result;
    }
    final succeeded = (await store.read()).copyWith(
      lastAttemptAt: clock,
      lastSuccessAt: clock,
      lastErrorCode: null,
      lastIncludedPhotos: 4,
      lastOmittedPhotos: 3,
      lastSizeBytes: 2048,
    );
    await store.write(succeeded);
    return BackupRunResult(
      outcome: ScheduledBackupOutcome.success,
      schedule: succeeded,
    );
  }

  @override
  Future<BackupRunResult> runScheduled() async => BackupRunResult(
    outcome: ScheduledBackupOutcome.skipped,
    schedule: await store.read(),
  );

  @override
  Future<BackupRunResult> catchUpIfDue() => runScheduled();

  @override
  Future<void> clearForDataDeletion() async {}
}

void main() {
  late _MemoryStore store;
  late _ScreenDestination destination;
  late _FakeService service;
  late ScheduledBackupController controller;
  final clock = DateTime(2026, 7, 1, 9, 30);
  const folder = BackupFolderRef(
    kind: 'fake',
    id: 'folder-id',
    label: 'Backups',
  );

  BackupSchedule enabledSchedule({
    String? lastErrorCode,
    DateTime? lastSuccessAt,
    int lastOmittedPhotos = 0,
    int lastSizeBytes = 0,
  }) => BackupSchedule(
    enabled: true,
    enabledAt: clock.subtract(const Duration(days: 2)),
    destinationKind: folder.kind,
    destinationId: folder.id,
    destinationLabel: folder.label,
    lastSuccessAt: lastSuccessAt,
    lastAttemptAt: lastSuccessAt,
    lastErrorCode: lastErrorCode,
    lastOmittedPhotos: lastOmittedPhotos,
    lastSizeBytes: lastSizeBytes,
  );

  setUp(() {
    store = _MemoryStore();
    destination = _ScreenDestination()..pickResult = folder;
    service = _FakeService(store, destination, clock);
    controller = ScheduledBackupController(
      service: service,
      store: store,
      destination: destination,
    );
  });

  tearDown(() {
    controller.dispose();
  });

  Widget app({Locale locale = const Locale('en')}) => MaterialApp(
    locale: locale,
    localizationsDelegates: const [
      S.delegate,
      GlobalMaterialLocalizations.delegate,
      GlobalWidgetsLocalizations.delegate,
      GlobalCupertinoLocalizations.delegate,
    ],
    supportedLocales: S.supportedLocales,
    home: ScheduledBackupScreen(controller: controller),
  );

  testWidgets(
    'disabled screen explains the feature and has only the enable action',
    (tester) async {
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      expect(find.text(l10nEn.scheduledBackupTitle), findsOneWidget);
      expect(
        find.text(l10nEn.scheduledBackupDisabledDescription),
        findsOneWidget,
      );
      expect(
        find.text(l10nEn.scheduledBackupUnencryptedWarning),
        findsOneWidget,
      );
      expect(find.text(l10nEn.scheduledBackupSystemDelayNote), findsOneWidget);
      expect(
        find.text(l10nEn.scheduledBackupExistingCopiesNote),
        findsOneWidget,
      );
      expect(
        find.text(l10nEn.scheduledBackupChooseFolderEnable),
        findsOneWidget,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-enable'),
        findsOneWidget,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-status'),
        findsNothing,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-folder'),
        findsNothing,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-run-now'),
        findsNothing,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-disable'),
        findsNothing,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-error'),
        findsNothing,
      );

      final visibleText = tester
          .widgetList<Text>(find.byType(Text))
          .map((text) => text.data ?? '')
          .join('\n');
      expect(RegExp('[А-Яа-яЁё]').hasMatch(visibleText), isFalse);
    },
  );

  testWidgets('Russian locale localizes the screen and actions', (
    tester,
  ) async {
    await tester.pumpWidget(app(locale: const Locale('ru')));
    await tester.pumpAndSettle();

    expect(find.text('Копия по расписанию'), findsOneWidget);
    expect(find.text('Выбрать папку и включить'), findsOneWidget);
    expect(
      find.text(
        'Раз в неделю приложение сохраняет копию данных в выбранную вами папку. '
        'Без интернета и без облака.',
      ),
      findsOneWidget,
    );
    expect(find.textContaining('Копия не шифруется'), findsOneWidget);
    expect(find.text('Scheduled backup'), findsNothing);
  });

  testWidgets('choosing a folder enables the schedule and shows the folder', (
    tester,
  ) async {
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsIdentifier('scheduled-backup-enable'));
    await tester.pumpAndSettle();

    expect(destination.pickCalls, 1);
    expect(service.enableCalls, [folder]);
    expect(store.state.enabled, isTrue);
    expect(store.state.destinationLabel, 'Backups');
    expect(find.text('Backups'), findsOneWidget);
    expect(find.text(l10nEn.scheduledBackupEnabledLabel), findsOneWidget);
    expect(find.text(l10nEn.scheduledBackupNoCopiesYet), findsOneWidget);
    expect(
      find.bySemanticsIdentifier('scheduled-backup-folder'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsIdentifier('scheduled-backup-status'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsIdentifier('scheduled-backup-change-folder'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsIdentifier('scheduled-backup-run-now'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsIdentifier('scheduled-backup-disable'),
      findsOneWidget,
    );
    expect(find.bySemanticsIdentifier('scheduled-backup-enable'), findsNothing);
    expect(find.bySemanticsIdentifier('scheduled-backup-error'), findsNothing);
  });

  testWidgets('cancelling the folder picker is not shown as an error', (
    tester,
  ) async {
    destination.pickResult = null;
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsIdentifier('scheduled-backup-enable'));
    await tester.pumpAndSettle();

    expect(destination.pickCalls, 1);
    expect(service.enableCalls, isEmpty);
    expect(store.state.enabled, isFalse);
    expect(find.bySemanticsIdentifier('scheduled-backup-error'), findsNothing);
    expect(
      find.bySemanticsIdentifier('scheduled-backup-enable'),
      findsOneWidget,
    );
    final button = tester.widget<FilledButton>(
      find.descendant(
        of: find.bySemanticsIdentifier('scheduled-backup-enable'),
        matching: find.byType(FilledButton),
      ),
    );
    expect(button.onPressed, isNotNull);
  });

  testWidgets(
    'failed task registration shows the schedule error and lets the user retry',
    (tester) async {
      service.enableError = StateError('scheduler unavailable');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsIdentifier('scheduled-backup-enable'));
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsIdentifier('scheduled-backup-error'),
        findsOneWidget,
      );
      expect(
        find.text(l10nEn.scheduledBackupErrorScheduleFailed),
        findsOneWidget,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-enable'),
        findsOneWidget,
      );
      expect(
        find.text(l10nEn.scheduledBackupChooseFolderEnable),
        findsOneWidget,
      );

      service.enableError = null;
      await tester.tap(find.bySemanticsIdentifier('scheduled-backup-enable'));
      await tester.pumpAndSettle();
      expect(
        find.bySemanticsIdentifier('scheduled-backup-error'),
        findsNothing,
      );
      expect(store.state.enabled, isTrue);
    },
  );

  testWidgets(
    'saving a copy shows progress, disables actions and then reports details',
    (tester) async {
      store.state = enabledSchedule();
      service.runNowGate = Completer<void>();
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      await tester.tap(find.bySemanticsIdentifier('scheduled-backup-run-now'));
      await tester.pump();

      expect(find.text(l10nEn.scheduledBackupSaving), findsOneWidget);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      expect(find.text(l10nEn.scheduledBackupNoCopiesYet), findsNothing);
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.bySemanticsIdentifier('scheduled-backup-run-now'),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.descendant(
                of: find.bySemanticsIdentifier('scheduled-backup-disable'),
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.descendant(
                of: find.bySemanticsIdentifier(
                  'scheduled-backup-change-folder',
                ),
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNull,
      );

      service.runNowGate!.complete();
      await tester.pumpAndSettle();

      expect(find.text(l10nEn.scheduledBackupSaving), findsNothing);
      expect(find.text(l10nEn.scheduledBackupSaved), findsOneWidget);
      expect(find.textContaining('Last copy:'), findsOneWidget);
      expect(find.text('Size: 2 KB'), findsOneWidget);
      expect(
        find.textContaining('Photos over the 100 MB limit'),
        findsOneWidget,
      );
      expect(find.textContaining('3'), findsWidgets);
      expect(
        find.bySemanticsIdentifier('scheduled-backup-error'),
        findsNothing,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.bySemanticsIdentifier('scheduled-backup-run-now'),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNotNull,
      );
      expect(
        tester
            .widget<OutlinedButton>(
              find.descendant(
                of: find.bySemanticsIdentifier('scheduled-backup-disable'),
                matching: find.byType(OutlinedButton),
              ),
            )
            .onPressed,
        isNotNull,
      );
    },
  );

  testWidgets('storage failure offers retry without removing the folder', (
    tester,
  ) async {
    store.state = enabledSchedule();
    service.runNowOutcomes.add(
      BackupRunResult(
        outcome: ScheduledBackupOutcome.failure,
        schedule: enabledSchedule(
          lastErrorCode: 'storageFull',
        ).copyWith(lastAttemptAt: clock),
        failure: const BackupFailure(BackupFailureCode.storageFull),
      ),
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsIdentifier('scheduled-backup-run-now'));
    await tester.pumpAndSettle();

    expect(
      find.bySemanticsIdentifier('scheduled-backup-error'),
      findsOneWidget,
    );
    expect(find.text(l10nEn.scheduledBackupErrorStorageFull), findsOneWidget);
    expect(
      find.bySemanticsIdentifier('scheduled-backup-retry'),
      findsOneWidget,
    );
    expect(find.text(l10nEn.scheduledBackupRetry), findsOneWidget);
    expect(
      find.bySemanticsIdentifier('scheduled-backup-change-folder'),
      findsOneWidget,
    );

    await tester.tap(find.bySemanticsIdentifier('scheduled-backup-retry'));
    await tester.pumpAndSettle();

    expect(service.runNowCallCount, 2);
    expect(find.bySemanticsIdentifier('scheduled-backup-error'), findsNothing);
    expect(find.text(l10nEn.scheduledBackupSaved), findsOneWidget);
    expect(find.text('Size: 2 KB'), findsOneWidget);
  });

  testWidgets(
    'lost folder permission hides normal actions and asks to choose again',
    (tester) async {
      store.state = enabledSchedule(lastErrorCode: 'permissionLost');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      expect(
        find.bySemanticsIdentifier('scheduled-backup-error'),
        findsOneWidget,
      );
      expect(
        find.text(l10nEn.scheduledBackupErrorPermissionLost),
        findsOneWidget,
      );
      expect(
        find.bySemanticsIdentifier('scheduled-backup-change-folder'),
        findsOneWidget,
      );
      expect(
        find.text(l10nEn.scheduledBackupChooseFolderAgain),
        findsOneWidget,
      );
      expect(
        tester
            .widget<FilledButton>(
              find.descendant(
                of: find.bySemanticsIdentifier('scheduled-backup-run-now'),
                matching: find.byType(FilledButton),
              ),
            )
            .onPressed,
        isNull,
      );

      await tester.tap(
        find.bySemanticsIdentifier('scheduled-backup-change-folder'),
      );
      await tester.pumpAndSettle();

      expect(destination.pickCalls, 1);
      expect(service.enableCalls, [folder]);
      expect(
        find.bySemanticsIdentifier('scheduled-backup-error'),
        findsNothing,
      );
      expect(find.text(l10nEn.scheduledBackupNoCopiesYet), findsOneWidget);
      expect(
        find.bySemanticsIdentifier('scheduled-backup-change-folder'),
        findsOneWidget,
      );
    },
  );

  testWidgets(
    'folder missing shows choose again and missing folder stays actionable',
    (tester) async {
      store.state = enabledSchedule(lastErrorCode: 'folderMissing');
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      expect(
        find.text(l10nEn.scheduledBackupErrorFolderMissing),
        findsOneWidget,
      );
      expect(
        find.text(l10nEn.scheduledBackupChooseFolderAgain),
        findsOneWidget,
      );
      expect(find.text(l10nEn.scheduledBackupChangeFolder), findsNothing);
    },
  );

  testWidgets('turn off returns to the disabled state', (tester) async {
    store.state = enabledSchedule(
      lastSuccessAt: clock.subtract(const Duration(days: 3)),
    );
    await tester.pumpWidget(app());
    await tester.pumpAndSettle();

    await tester.tap(find.bySemanticsIdentifier('scheduled-backup-disable'));
    await tester.pumpAndSettle();

    expect(service.disableCallCount, 1);
    expect(store.state.enabled, isFalse);
    expect(
      find.bySemanticsIdentifier('scheduled-backup-enable'),
      findsOneWidget,
    );
    expect(
      find.bySemanticsIdentifier('scheduled-backup-disable'),
      findsNothing,
    );
    expect(
      find.text(l10nEn.scheduledBackupDisabledDescription),
      findsOneWidget,
    );
  });

  testWidgets(
    'enabled screen without folder label falls back to generic wording',
    (tester) async {
      store.state = BackupSchedule(
        enabled: true,
        enabledAt: clock,
        destinationKind: 'fake',
        destinationId: 'id',
        destinationLabel: '   ',
      );
      await tester.pumpWidget(app());
      await tester.pumpAndSettle();

      expect(find.text(l10nEn.scheduledBackupFolderUnknown), findsOneWidget);
      expect(find.text(l10nEn.scheduledBackupNoCopiesYet), findsOneWidget);
      expect(find.textContaining('Next copy: not before'), findsOneWidget);
      expect(find.text(l10nEn.scheduledBackupSaved), findsNothing);
    },
  );
}
