import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/backup/backup_archive_writer.dart';
import 'package:opennutritracker/core/utils/backup/backup_assembler.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';
import 'package:opennutritracker/core/utils/backup/backup_task_scheduler.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_service.dart';
import 'package:opennutritracker/core/utils/lazy_backup.dart';

class _FakeDestination implements BackupDestination {
  final Map<String, List<int>> files = {};
  BackupFolderRef? picked;
  Object? pickError;
  Object? checkError;
  Object? listError;
  Object? writeError;
  Object? deleteError;
  int writeCalls = 0;
  int checkCalls = 0;
  int listCalls = 0;
  final deletes = <String>[];

  @override
  String get kind => 'fake';

  @override
  Future<BackupFolderRef?> pickFolder() async {
    if (pickError != null) throw pickError!;
    return picked;
  }

  @override
  Future<BackupFolderRef> checkFolder(BackupFolderRef folder) async {
    checkCalls++;
    if (checkError != null) throw checkError!;
    return BackupFolderRef(
      kind: folder.kind,
      id: folder.id,
      label: folder.label.isEmpty ? 'Backups' : folder.label,
    );
  }

  @override
  Future<List<String>> listOwnFiles(BackupFolderRef folder) async {
    listCalls++;
    if (listError != null) throw listError!;
    return files.keys.where(isOwnBackupFileName).toList();
  }

  @override
  Future<void> writeArchive({
    required BackupFolderRef folder,
    required File source,
    required String fileName,
  }) async {
    writeCalls++;
    if (writeError != null) throw writeError!;
    files[fileName] = await source.readAsBytes();
  }

  @override
  Future<void> deleteFile(BackupFolderRef folder, String fileName) async {
    if (deleteError != null) throw deleteError!;
    deletes.add(fileName);
    files.remove(fileName);
  }
}

class _FakeAssembler implements BackupAssembler {
  _FakeAssembler({this.result = const LazyBackupResult()});

  final LazyBackupResult result;
  Object? error;
  bool failAfterWrite = false;
  int calls = 0;
  Completer<void>? entered;
  Completer<void>? release;

  @override
  Future<LazyBackupResult> assembleJsonToSink(
    BackupArchiveSink sink, {
    String userActivityJsonFileName = BackupFileNames.userActivity,
    String userIntakeJsonFileName = BackupFileNames.userIntake,
    String trackedDayJsonFileName = BackupFileNames.trackedDay,
    String recipeJsonFileName = BackupFileNames.recipe,
    String weightLogJsonFileName = BackupFileNames.weightLog,
    String customActivityTemplateJsonFileName =
        BackupFileNames.customActivityTemplate,
    String goalSettingsJsonFileName = BackupFileNames.goalSettings,
    String favouriteJsonFileName = BackupFileNames.favourite,
    Directory? lazyRoot,
    int photoBudgetBytes = LazyBackup.photoBudgetBytes,
  }) async {
    calls++;
    entered?.complete();
    if (release != null) await release!.future;
    if (error != null) throw error!;
    await sink.addBytes('sample.json', utf8.encode('{"ok":true}'));
    if (failAfterWrite) throw StateError('archive failure');
    return result;
  }
}

class _FakeScheduler implements BackupTaskScheduler {
  final calls = <String>[];
  Object? scheduleError;
  Object? reconcileError;
  Object? cancelError;

  @override
  Future<void> schedule(BackupSchedule schedule) async {
    calls.add('schedule');
    if (scheduleError != null) throw scheduleError!;
  }

  @override
  Future<void> reconcileAfterRun(BackupSchedule schedule) async {
    calls.add('reconcile');
    if (reconcileError != null) throw reconcileError!;
  }

  @override
  Future<void> cancel() async {
    calls.add('cancel');
    if (cancelError != null) throw cancelError!;
  }
}

void main() {
  late Directory temp;
  late Directory cache;
  late BackupScheduleStore store;
  late _FakeDestination destination;
  late _FakeScheduler scheduler;
  late _FakeAssembler assembler;
  late DateTime now;
  late bool hasProfile;

  ScheduledBackupService service() => ScheduledBackupService(
    store: store,
    destination: destination,
    scheduler: scheduler,
    assembler: assembler,
    staging: BackupStaging(cacheDirectory: () async => cache),
    clock: () => now,
    hasActiveProfile: () => hasProfile,
  );

  const folder = BackupFolderRef(
    kind: 'fake',
    id: 'folder-id',
    label: 'Backups',
  );

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('scheduled_backup_service_');
    cache = Directory('${temp.path}${Platform.pathSeparator}cache');
    await cache.create();
    store = BackupScheduleStore(documentsDirectory: () async => temp);
    destination = _FakeDestination()..picked = folder;
    scheduler = _FakeScheduler();
    assembler = _FakeAssembler();
    now = DateTime.utc(2026, 6, 1, 10);
    hasProfile = true;
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('enable stores folder, starts task and can immediately run', () async {
    final sut = service();
    final enabled = await sut.enable(folder);
    expect(enabled.enabled, isTrue);
    expect(enabled.enabledAt, now);
    expect(enabled.destinationId, 'folder-id');
    expect((await store.read()).toJson(), enabled.toJson());
    expect(scheduler.calls, ['schedule']);

    final result = await sut.runNow();
    expect(result.outcome, ScheduledBackupOutcome.success);
    expect(result.ran, isTrue);
    expect(destination.files, hasLength(1));
    final name = destination.files.keys.single;
    expect(name, backupArchiveFileName(now, const []));
    final archive = ZipDecoder().decodeBytes(destination.files[name]!);
    expect(archive.files.map((f) => f.name), ['sample.json']);
    expect(
      utf8.decode(archive.files.single.content as List<int>),
      '{"ok":true}',
    );
    final saved = await store.read();
    expect(saved.lastSuccessAt, now);
    expect(saved.lastErrorCode, isNull);
    expect(saved.lastSizeBytes, destination.files[name]!.length);
    expect(scheduler.calls, ['schedule', 'reconcile']);
    final stagingDir = Directory(
      '${cache.path}${Platform.pathSeparator}backup_staging',
    );
    expect(await stagingDir.list().toList(), isEmpty);
  });

  test(
    'enable keeps counters for the same folder and resets for a new one',
    () async {
      final sut = service();
      await sut.enable(folder);
      await sut.runNow();
      now = now.add(const Duration(hours: 2));
      final same = await sut.enable(folder);
      expect(same.enabledAt, DateTime.utc(2026, 6, 1, 10));
      expect(same.lastSuccessAt, DateTime.utc(2026, 6, 1, 10));
      now = now.add(const Duration(minutes: 1));
      final other = await sut.enable(
        const BackupFolderRef(kind: 'fake', id: 'other', label: 'Other'),
      );
      expect(other.enabledAt, now);
      expect(other.lastSuccessAt, isNull);
    },
  );

  test('enable restores previous state when task registration fails', () async {
    final sut = service();
    final previous = await sut.enable(folder);
    scheduler.scheduleError = StateError('no scheduler');
    await expectLater(
      sut.enable(
        const BackupFolderRef(kind: 'fake', id: 'other', label: 'Other'),
      ),
      throwsA(
        isA<BackupFailure>().having(
          (f) => f.code,
          'code',
          BackupFailureCode.scheduleFailed,
        ),
      ),
    );
    expect((await store.read()).toJson(), previous.toJson());
  });

  test(
    'disable keeps state and existing files, and tolerates cancel errors',
    () async {
      final sut = service();
      await sut.enable(folder);
      await sut.runNow();
      final before = Map.of(destination.files);
      scheduler.cancelError = StateError('cancel failed');
      final disabled = await sut.disable();
      expect(disabled.enabled, isFalse);
      expect(disabled.hasDestination, isTrue);
      expect((await store.read()).enabled, isFalse);
      expect(destination.files, before);
      expect(destination.deletes, isEmpty);
      expect(scheduler.calls.last, 'cancel');
    },
  );

  test('scheduled run is skipped when disabled or not due', () async {
    final sut = service();
    expect((await sut.runScheduled()).outcome, ScheduledBackupOutcome.skipped);
    await sut.enable(folder);
    now = now.add(const Duration(days: 6));
    expect((await sut.runScheduled()).outcome, ScheduledBackupOutcome.skipped);
    expect((await sut.catchUpIfDue()).outcome, ScheduledBackupOutcome.skipped);
    expect(assembler.calls, 0);
    expect((await store.read()).lastAttemptAt, isNull);
  });

  test('catch-up runs on resume when the weekly deadline has passed', () async {
    final sut = service();
    await sut.enable(folder);
    now = now.add(const Duration(days: 7, minutes: 3));
    final result = await sut.catchUpIfDue();
    expect(result.outcome, ScheduledBackupOutcome.success);
    expect(assembler.calls, 1);
    expect((await store.read()).lastSuccessAt, now);
  });

  test(
    'runNow requires a folder and does not schedule when disabled',
    () async {
      final sut = service();
      await expectLater(
        sut.runNow(),
        throwsA(
          isA<BackupFailure>().having(
            (f) => f.code,
            'code',
            BackupFailureCode.folderMissing,
          ),
        ),
      );
      await sut.enable(folder);
      await sut.disable();
      scheduler.calls.clear();
      final result = await sut.runNow();
      expect(result.outcome, ScheduledBackupOutcome.success);
      expect(result.schedule.enabled, isFalse);
      expect(scheduler.calls, isEmpty);
    },
  );

  test('no active profile fails without touching the folder', () async {
    hasProfile = false;
    final sut = service();
    await sut.enable(folder);
    now = now.add(const Duration(days: 7));
    final result = await sut.runScheduled();
    expect(result.outcome, ScheduledBackupOutcome.failure);
    expect(result.failure!.code, BackupFailureCode.noProfile);
    expect(destination.checkCalls, 0);
    expect(destination.writeCalls, 0);
    final saved = await store.read();
    expect(saved.lastErrorCode, 'noProfile');
    expect(saved.lastAttemptAt, now);
    expect(saved.lastSuccessAt, isNull);
    expect(scheduler.calls, ['schedule', 'reconcile']);
  });

  test(
    'folder errors are mapped and existing archives stay untouched',
    () async {
      final cases = <(BackupFailureCode, void Function(_FakeDestination))>[
        (
          BackupFailureCode.permissionLost,
          (d) => d.checkError = const BackupFailure(
            BackupFailureCode.permissionLost,
          ),
        ),
        (
          BackupFailureCode.folderMissing,
          (d) => d.checkError = const BackupFailure(
            BackupFailureCode.folderMissing,
          ),
        ),
        (
          BackupFailureCode.storageFull,
          (d) =>
              d.writeError = const BackupFailure(BackupFailureCode.storageFull),
        ),
        (
          BackupFailureCode.writeFailed,
          (d) => d.writeError = StateError('disk error'),
        ),
        (
          BackupFailureCode.permissionLost,
          (d) => d.listError = const BackupFailure(
            BackupFailureCode.permissionLost,
          ),
        ),
      ];
      for (final (code, configure) in cases) {
        destination = _FakeDestination()..picked = folder;
        destination.files['easedown-backup-2026-01-01-000000.zip'] = [1, 2, 3];
        scheduler = _FakeScheduler();
        assembler = _FakeAssembler();
        final sut = service();
        await sut.enable(folder);
        configure(destination);
        now = now.add(const Duration(days: 7));
        final result = await sut.runScheduled();
        expect(
          result.outcome,
          ScheduledBackupOutcome.failure,
          reason: code.name,
        );
        expect(result.failure!.code, code, reason: code.name);
        expect(destination.files['easedown-backup-2026-01-01-000000.zip'], [
          1,
          2,
          3,
        ]);
        expect((await store.read()).lastErrorCode, code.name);
        expect((await store.read()).lastSuccessAt, isNull);
        final stagingDir = Directory(
          '${cache.path}${Platform.pathSeparator}backup_staging',
        );
        expect(await stagingDir.list().toList(), isEmpty);
      }
    },
  );

  test('archive assembly failure is recorded and staging is cleaned', () async {
    assembler.error = StateError('assembly failed');
    final sut = service();
    await sut.enable(folder);
    now = now.add(const Duration(days: 7));
    final result = await sut.runScheduled();
    expect(result.failure!.code, BackupFailureCode.archiveFailed);
    expect(destination.writeCalls, 0);
    expect(scheduler.calls, ['schedule', 'reconcile']);
    final stagingDir = Directory(
      '${cache.path}${Platform.pathSeparator}backup_staging',
    );
    expect(await stagingDir.list().toList(), isEmpty);
  });

  test(
    'failure after partial archive write removes the partial sink',
    () async {
      assembler.failAfterWrite = true;
      final sut = service();
      await sut.enable(folder);
      now = now.add(const Duration(days: 7));
      final result = await sut.runScheduled();
      expect(result.failure!.code, BackupFailureCode.archiveFailed);
      final stagingDir = Directory(
        '${cache.path}${Platform.pathSeparator}backup_staging',
      );
      expect(await stagingDir.list().toList(), isEmpty);
    },
  );

  test(
    'success records photo counters and applies retention to own files only',
    () async {
      destination.files.addAll({
        'easedown-backup-2026-01-01-000000.zip': [1],
        'easedown-backup-2026-01-02-000000.zip': [1],
        'easedown-backup-2026-01-03-000000.zip': [1],
        'easedown-backup-2026-01-04-000000.zip': [1],
        'notes.zip': [9],
      });
      assembler = _FakeAssembler(
        result: const LazyBackupResult(
          includedJsonFiles: 3,
          includedPhotos: 2,
          omittedPhotos: 4,
          includedPhotoBytes: 500,
        ),
      );
      final sut = service();
      await sut.enable(folder);
      await sut.runNow();
      final saved = await store.read();
      expect(saved.lastIncludedPhotos, 2);
      expect(saved.lastOmittedPhotos, 4);
      expect(destination.deletes, ['easedown-backup-2026-01-01-000000.zip']);
      expect(destination.files.keys, contains('notes.zip'));
      expect(destination.files.keys.where(isOwnBackupFileName), hasLength(4));
    },
  );

  test(
    'retention delete failure does not turn a saved backup into a failure',
    () async {
      destination.files.addAll({
        for (var day = 1; day <= 5; day++)
          'easedown-backup-2026-01-0$day-000000.zip': [1],
      });
      destination.deleteError = StateError('no delete');
      final sut = service();
      await sut.enable(folder);
      final result = await sut.runNow();
      expect(result.outcome, ScheduledBackupOutcome.success);
    },
  );

  test('reclaims a stale lock guard left by a crashed isolate', () async {
    final sut = service();
    await sut.enable(folder);
    final guard = BackupScheduleStore.guardFileFor(await store.lockFile());
    await guard.writeAsString('crashed-owner');
    await guard.setLastModified(
      DateTime.now().subtract(const Duration(minutes: 5)),
    );

    final result = await sut.runNow();

    expect(result.outcome, ScheduledBackupOutcome.success);
    expect(await guard.exists(), isFalse);
    expect(destination.files, hasLength(1));
  });

  test(
    'concurrent scheduled runs wait on the lock and only one backup runs',
    () async {
      final sut = service();
      await sut.enable(folder);
      now = now.add(const Duration(days: 7));
      assembler.entered = Completer<void>();
      assembler.release = Completer<void>();
      final first = sut.runScheduled();
      await assembler.entered!.future;
      final second = sut.runScheduled();
      await Future<void>.delayed(const Duration(milliseconds: 50));
      assembler.release!.complete();
      final results = await Future.wait([first, second]);
      expect(results.map((r) => r.outcome).toList(), [
        ScheduledBackupOutcome.success,
        ScheduledBackupOutcome.skipped,
      ]);
      expect(assembler.calls, 1);
      expect(destination.files, hasLength(1));
    },
  );

  test(
    'clearForDataDeletion cancels task and removes private state only',
    () async {
      final sut = service();
      await sut.enable(folder);
      await sut.runNow();
      final externalBefore = Map.of(destination.files);
      await sut.clearForDataDeletion();
      expect(scheduler.calls.last, 'cancel');
      expect(await (await store.stateFile()).exists(), isFalse);
      expect(await (await store.lockFile()).exists(), isFalse);
      expect(
        (await temp.list().toList()).map(
          (e) => e.path.split(Platform.pathSeparator).last,
        ),
        ['cache'],
      );
      expect(destination.files, externalBefore);
      expect(destination.deletes, isEmpty);
    },
  );
}
