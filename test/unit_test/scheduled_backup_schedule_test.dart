import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';

void main() {
  group('BackupSchedule timing', () {
    final enabledAt = DateTime.utc(2026, 3, 1, 10);

    BackupSchedule enabled({
      DateTime? lastSuccess,
      DateTime? lastAttempt,
      String? error,
    }) => BackupSchedule(
      enabled: true,
      enabledAt: enabledAt,
      destinationKind: 'fake',
      destinationId: 'folder',
      destinationLabel: 'Backups',
      lastSuccessAt: lastSuccess,
      lastAttemptAt: lastAttempt,
      lastErrorCode: error,
    );

    test('next copy is one week after enabling or last success', () {
      expect(
        nextBackupDueAt(enabled()),
        enabledAt.add(const Duration(days: 7)),
      );
      final success = DateTime.utc(2026, 3, 2, 12);
      expect(
        nextBackupDueAt(enabled(lastSuccess: success)),
        success.add(const Duration(days: 7)),
      );
    });

    test('disabled or missing folder has no due date', () {
      expect(nextBackupDueAt(const BackupSchedule()), isNull);
      expect(
        nextBackupDueAt(const BackupSchedule(enabled: true, enabledAt: null)),
        isNull,
      );
      expect(
        nextBackupDueAt(
          BackupSchedule(
            enabled: true,
            enabledAt: enabledAt,
            destinationKind: 'fake',
          ),
        ),
        isNull,
      );
    });

    test('failure waits 24 hours before retrying', () {
      final attempt = enabledAt.add(const Duration(days: 7));
      final due = nextBackupDueAt(
        enabled(lastAttempt: attempt, error: 'writeFailed'),
      );
      expect(due, attempt.add(const Duration(hours: 24)));
      expect(
        isBackupDue(enabled(), enabledAt.add(const Duration(days: 7))),
        isTrue,
      );
      expect(
        isBackupDue(
          enabled(lastAttempt: attempt, error: 'writeFailed'),
          attempt.add(const Duration(hours: 23)),
        ),
        isFalse,
      );
    });

    test('retry cooldown does not shorten the weekly schedule', () {
      final success = DateTime.utc(2026, 3, 2, 12);
      final attempt = success.add(const Duration(days: 7, minutes: 1));
      final due = nextBackupDueAt(
        enabled(
          lastSuccess: success,
          lastAttempt: attempt,
          error: 'writeFailed',
        ),
      );
      expect(due, attempt.add(const Duration(hours: 24)));
    });

    test('timezone offsets are normalized to UTC across a clock change', () {
      final withOffset = BackupSchedule.fromJson({
        'version': 1,
        'enabled': true,
        'enabledAt': '2026-03-28T23:30:00+03:00',
        'destinationKind': 'fake',
        'destinationId': 'folder',
      });
      expect(withOffset.enabledAt, DateTime.utc(2026, 3, 28, 20, 30));
      expect(nextBackupDueAt(withOffset), DateTime.utc(2026, 4, 4, 20, 30));
      final encoded = withOffset.toJson();
      expect(encoded['enabledAt'], '2026-03-28T20:30:00.000Z');
      expect(BackupSchedule.fromJson(encoded).enabledAt, withOffset.enabledAt);
    });
  });

  group('retention and archive names', () {
    test('retention keeps four newest app files and ignores foreign names', () {
      final names = [
        'easedown-backup-2026-01-01-100000.zip',
        'easedown-backup-2026-01-02-100000.zip',
        'easedown-backup-2026-01-03-100000.zip',
        'easedown-backup-2026-01-04-100000.zip',
        'easedown-backup-2026-01-05-100000.zip',
        'notes.zip',
        'easedown-backup-new.part',
        'easedown-backup-..zip',
      ];
      expect(nextRetentionDeletes(names), [
        'easedown-backup-2026-01-01-100000.zip',
      ]);
    });

    test('archive name uses local time and avoids overwrite suffixes', () {
      final now = DateTime(2026, 7, 8, 9, 5, 4);
      expect(
        backupArchiveFileName(now, const []),
        'easedown-backup-2026-07-08-090504.zip',
      );
      expect(
        backupArchiveFileName(now, const [
          'easedown-backup-2026-07-08-090504.zip',
          'easedown-backup-2026-07-08-090504-2.zip',
        ]),
        'easedown-backup-2026-07-08-090504-3.zip',
      );
    });
  });

  group('BackupScheduleStore', () {
    late Directory temp;

    setUp(() async {
      temp = await Directory.systemTemp.createTemp('scheduled_backup_store_');
    });

    tearDown(() async {
      if (await temp.exists()) await temp.delete(recursive: true);
    });

    BackupScheduleStore store() =>
        BackupScheduleStore(documentsDirectory: () async => temp);

    test(
      'round-trips state and writes atomically without temp leftovers',
      () async {
        final sut = store();
        final state = BackupSchedule(
          enabled: true,
          enabledAt: DateTime.utc(2026, 5, 1, 8),
          destinationKind: 'fake',
          destinationId: 'id-1',
          destinationLabel: 'My backups',
          lastAttemptAt: DateTime.utc(2026, 5, 2, 9),
          lastSuccessAt: DateTime.utc(2026, 5, 2, 9, 1),
          lastIncludedPhotos: 3,
          lastOmittedPhotos: 2,
          lastSizeBytes: 12345,
        );
        await sut.write(state);
        final loaded = await sut.read();
        expect(loaded.toJson(), state.toJson());
        final files = temp
            .listSync()
            .map((e) => e.path.split(Platform.pathSeparator).last)
            .toList();
        expect(files, [BackupScheduleStore.fileName]);
        await sut.write(state.copyWith(destinationLabel: 'Renamed'));
        expect((await sut.read()).destinationLabel, 'Renamed');
      },
    );

    test('broken or unsupported state is treated as disabled', () async {
      final sut = store();
      final file = await sut.stateFile();
      await file.writeAsString('{not json');
      expect((await sut.read()).toJson(), const BackupSchedule().toJson());
      await file.writeAsString(jsonEncode({'version': 99, 'enabled': true}));
      expect((await sut.read()).toJson(), const BackupSchedule().toJson());
    });

    test('clear removes state, temp and lock files', () async {
      final sut = store();
      await sut.write(const BackupSchedule());
      final lock = await sut.lockFile();
      await lock.writeAsString('lock');
      final tempFile = File('${(await sut.stateFile()).path}.tmp');
      await tempFile.writeAsString('partial');
      await sut.clear();
      await sut.removeLockFile();
      expect(await (await sut.stateFile()).exists(), isFalse);
      expect(await tempFile.exists(), isFalse);
      expect(await lock.exists(), isFalse);
    });
  });
}
