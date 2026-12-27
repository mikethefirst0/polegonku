import 'dart:async';
import 'dart:io';
import 'dart:math';

import 'package:archive/archive_io.dart';
import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/backup/backup_archive_writer.dart';
import 'package:opennutritracker/core/utils/backup/backup_assembler.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';
import 'package:opennutritracker/core/utils/backup/backup_task_scheduler.dart';
import 'package:opennutritracker/core/utils/lazy_backup.dart';

enum ScheduledBackupOutcome { skipped, success, failure }

class BackupRunResult {
  const BackupRunResult({
    required this.outcome,
    required this.schedule,
    this.failure,
  });

  final ScheduledBackupOutcome outcome;
  final BackupSchedule schedule;
  final BackupFailure? failure;

  bool get ran => outcome != ScheduledBackupOutcome.skipped;
}

/// Runs, schedules and records the weekly backup in a user-selected folder.
class ScheduledBackupService {
  ScheduledBackupService({
    required BackupScheduleStore store,
    required BackupDestination destination,
    required BackupTaskScheduler scheduler,
    required BackupAssembler assembler,
    BackupStaging? staging,
    DateTime Function()? clock,
    bool Function()? hasActiveProfile,
  }) : _store = store,
       _destination = destination,
       _scheduler = scheduler,
       _assembler = assembler,
       _staging = staging ?? BackupStaging(),
       _clock = clock ?? DateTime.now,
       _hasActiveProfile = hasActiveProfile ?? (() => true);

  final BackupScheduleStore _store;
  final BackupDestination _destination;
  final BackupTaskScheduler _scheduler;
  final BackupAssembler _assembler;
  final BackupStaging _staging;
  final DateTime Function() _clock;
  final bool Function() _hasActiveProfile;
  final Logger _log = Logger('ScheduledBackupService');

  /// Saves [destination], enables the weekly schedule and schedules the task.
  ///
  /// When the task cannot be scheduled the previous state is restored and
  /// [BackupFailureCode.scheduleFailed] is thrown.
  Future<BackupSchedule> enable(BackupFolderRef destination) {
    return _withLock(() async {
      final previous = await _store.read();
      final now = _clock().toUtc();
      final sameActiveDestination =
          previous.enabled &&
          previous.hasDestination &&
          previous.destinationKind == destination.kind &&
          previous.destinationId == destination.id;
      final next = sameActiveDestination
          ? previous.copyWith(
              destinationLabel: destination.label,
              lastErrorCode: null,
            )
          : BackupSchedule(
              enabled: true,
              enabledAt: now,
              destinationKind: destination.kind,
              destinationId: destination.id,
              destinationLabel: destination.label,
            );
      await _store.write(next);
      try {
        await _scheduler.schedule(next);
      } catch (_) {
        try {
          await _store.write(previous);
        } catch (_) {
          // The storage failure is less useful than the scheduling failure.
        }
        throw const BackupFailure(BackupFailureCode.scheduleFailed);
      }
      return next;
    });
  }

  /// Turns the schedule off and cancels the platform task without touching
  /// archives already saved in the user's folder.
  Future<BackupSchedule> disable() {
    return _withLock(() async {
      final previous = await _store.read();
      final next = previous.copyWith(enabled: false);
      await _store.write(next);
      try {
        await _scheduler.cancel();
      } catch (error) {
        _log.warning(
          'Could not cancel the scheduled backup task '
          '(${error.runtimeType})',
        );
      }
      return next;
    });
  }

  /// Runs the task when it is due and enabled.
  Future<BackupRunResult> runScheduled() {
    return _runLocked(manual: false);
  }

  /// Runs a backup immediately when a folder has been selected.
  Future<BackupRunResult> runNow() {
    return _runLocked(manual: true);
  }

  /// Catches up a missed scheduled backup; safe to call on app open/resume.
  Future<BackupRunResult> catchUpIfDue() => runScheduled();

  /// Cancels the task and removes schedule state during full data deletion.
  ///
  /// Archives already saved in the user's folder are left untouched.
  Future<void> clearForDataDeletion() async {
    await _withLock(() async {
      try {
        await _scheduler.cancel();
      } catch (error) {
        _log.warning(
          'Could not cancel the scheduled backup task during data deletion '
          '(${error.runtimeType})',
        );
      }
      await _store.clear();
    });
    try {
      await _store.removeLockFile();
    } catch (_) {
      // A concurrent process may still hold the lock on some platforms.
    }
  }

  Future<BackupRunResult> _runLocked({required bool manual}) {
    return _withLock(() async {
      final state = await _store.read();
      final now = _clock().toUtc();
      if (manual) {
        if (!state.hasDestination) {
          throw const BackupFailure(BackupFailureCode.folderMissing);
        }
      } else if (!isBackupDue(state, now)) {
        return BackupRunResult(
          outcome: ScheduledBackupOutcome.skipped,
          schedule: state,
        );
      }

      await _staging.cleanupOldFiles(now);

      var attempt = state.copyWith(lastAttemptAt: now, lastErrorCode: null);
      await _store.write(attempt);

      if (!_hasActiveProfile()) {
        return await _recordFailure(
          attempt,
          const BackupFailure(BackupFailureCode.noProfile),
          now,
        );
      }

      if (attempt.destinationKind != _destination.kind ||
          attempt.destinationId == null ||
          attempt.destinationId!.isEmpty) {
        return await _recordFailure(
          attempt,
          const BackupFailure(BackupFailureCode.folderMissing),
          now,
        );
      }

      final savedFolder = BackupFolderRef(
        kind: attempt.destinationKind!,
        id: attempt.destinationId!,
        label: attempt.destinationLabel ?? '',
      );
      BackupFolderRef folder;
      try {
        folder = await _destination.checkFolder(savedFolder);
      } on BackupFailure catch (failure) {
        return await _recordFailure(attempt, failure, now);
      } catch (_) {
        return await _recordFailure(
          attempt,
          const BackupFailure(BackupFailureCode.folderMissing),
          now,
        );
      }
      attempt = attempt.copyWith(
        destinationKind: folder.kind,
        destinationId: folder.id,
        destinationLabel: folder.label,
      );

      File? archiveFile;
      ZipFileSink? sink;
      LazyBackupResult? lazyResult;
      var sizeBytes = 0;
      try {
        try {
          archiveFile = await _staging.createArchiveFile(now);
          sink = ZipFileSink(archiveFile);
          lazyResult = await _assembler.assembleJsonToSink(sink);
          await sink.close();
          sink = null;
          sizeBytes = await archiveFile.length();
          if (sizeBytes <= 0) {
            throw const BackupFailure(BackupFailureCode.archiveFailed);
          }
          final input = InputFileStream(archiveFile.path);
          try {
            final archive = ZipDecoder().decodeStream(input);
            if (archive.isEmpty) {
              throw const BackupFailure(BackupFailureCode.archiveFailed);
            }
          } finally {
            await input.close();
          }
        } on BackupFailure catch (failure) {
          await sink?.abort();
          return await _recordFailure(attempt, failure, now);
        } catch (_) {
          await sink?.abort();
          return await _recordFailure(
            attempt,
            const BackupFailure(BackupFailureCode.archiveFailed),
            now,
          );
        }

        final source = archiveFile;
        final result = lazyResult;

        List<String> existing;
        try {
          existing = await _destination.listOwnFiles(folder);
        } on BackupFailure catch (failure) {
          return await _recordFailure(attempt, failure, now);
        } catch (_) {
          return await _recordFailure(
            attempt,
            const BackupFailure(BackupFailureCode.writeFailed),
            now,
          );
        }

        final fileName = backupArchiveFileName(now, existing);
        try {
          await _destination.writeArchive(
            folder: folder,
            source: source,
            fileName: fileName,
          );
        } on BackupFailure catch (failure) {
          return await _recordFailure(attempt, failure, now);
        } catch (_) {
          return await _recordFailure(
            attempt,
            const BackupFailure(BackupFailureCode.writeFailed),
            now,
          );
        }

        final succeeded = attempt.copyWith(
          lastSuccessAt: now,
          lastErrorCode: null,
          lastIncludedPhotos: result.includedPhotos,
          lastOmittedPhotos: result.omittedPhotos,
          lastSizeBytes: sizeBytes,
        );
        await _store.write(succeeded);

        await _applyRetention(folder, fileName);
        await _reconcileQuietly(succeeded);
        return BackupRunResult(
          outcome: ScheduledBackupOutcome.success,
          schedule: succeeded,
        );
      } finally {
        await sink?.abort();
        if (archiveFile != null) {
          await _staging.deleteQuietly(archiveFile);
        }
      }
    });
  }

  Future<void> _applyRetention(
    BackupFolderRef folder,
    String newFileName,
  ) async {
    try {
      final listed = await _destination.listOwnFiles(folder);
      final names = <String>{...listed, newFileName};
      final deletes = nextRetentionDeletes(names);
      for (final name in deletes) {
        try {
          await _destination.deleteFile(folder, name);
        } catch (error) {
          _log.warning(
            'Could not delete an old scheduled backup '
            '(${error.runtimeType})',
          );
        }
      }
    } catch (error) {
      _log.warning(
        'Could not list scheduled backups for retention '
        '(${error.runtimeType})',
      );
    }
  }

  Future<BackupRunResult> _recordFailure(
    BackupSchedule attempt,
    BackupFailure failure,
    DateTime now,
  ) async {
    final failed = attempt.copyWith(lastErrorCode: failure.code.name);
    await _store.write(failed);
    await _reconcileQuietly(failed);
    _log.warning('Scheduled backup failed: ${failure.code.name}');
    return BackupRunResult(
      outcome: ScheduledBackupOutcome.failure,
      schedule: failed,
      failure: failure,
    );
  }

  Future<void> _reconcileQuietly(BackupSchedule schedule) async {
    if (!schedule.enabled) return;
    try {
      await _scheduler.reconcileAfterRun(schedule);
    } catch (error) {
      _log.warning(
        'Could not reschedule the next backup (${error.runtimeType})',
      );
    }
  }

  static const _guardStaleAfter = Duration(minutes: 2);
  static const _guardHeartbeatInterval = Duration(seconds: 10);
  static const _lockRetryDelay = Duration(milliseconds: 20);

  Future<T> _withLock<T>(Future<T> Function() action) async {
    final lockFile = await _store.lockFile();
    if (!await lockFile.parent.exists()) {
      await lockFile.parent.create(recursive: true);
    }
    final handle = await lockFile.open(mode: FileMode.append);
    Timer? heartbeat;
    String? guardToken;
    final guardFile = BackupScheduleStore.guardFileFor(lockFile);
    try {
      // Windows reports an already held lock as an error instead of waiting,
      // so retry until the other run releases it.
      while (true) {
        try {
          await handle.lock(FileLock.exclusive);
          break;
        } on FileSystemException {
          await Future<void>.delayed(_lockRetryDelay);
        }
      }
      try {
        guardToken = await _acquireGuard(guardFile);
        heartbeat = Timer.periodic(_guardHeartbeatInterval, (_) {
          unawaited(
            guardFile.setLastModified(DateTime.now()).catchError((Object _) {}),
          );
        });
        return await action();
      } finally {
        heartbeat?.cancel();
        if (guardToken != null) {
          await _releaseGuard(guardFile, guardToken);
        }
        await handle.unlock();
      }
    } finally {
      await handle.close();
    }
  }

  Future<String> _acquireGuard(File guardFile) async {
    var missingRetries = 0;
    while (true) {
      try {
        final file = await guardFile.create(exclusive: true);
        final token =
            '$pid-${DateTime.now().microsecondsSinceEpoch}-'
            '${Random().nextInt(1 << 32)}';
        await file.writeAsString(token, flush: true);
        return token;
      } on FileSystemException {
        if (!await guardFile.exists()) {
          if (++missingRetries >= 3) rethrow;
          await Future<void>.delayed(_lockRetryDelay);
          continue;
        }
        missingRetries = 0;
        if (await _isGuardStale(guardFile)) {
          await _reclaimStaleGuard(guardFile);
          continue;
        }
        await Future<void>.delayed(_lockRetryDelay);
      }
    }
  }

  Future<bool> _isGuardStale(File guardFile) async {
    try {
      final modified = (await guardFile.stat()).modified;
      return DateTime.now().difference(modified) >= _guardStaleAfter;
    } catch (_) {
      return false;
    }
  }

  Future<void> _reclaimStaleGuard(File guardFile) async {
    final quarantine = File(
      '${guardFile.path}.stale-${DateTime.now().microsecondsSinceEpoch}-'
      '${Random().nextInt(1 << 32)}',
    );
    try {
      await guardFile.rename(quarantine.path);
      if (!await _isGuardStale(quarantine)) {
        // Another waiter replaced the stale guard between the check and the
        // rename. Put the fresh lock back when possible and keep waiting.
        try {
          if (!await guardFile.exists()) {
            await quarantine.rename(guardFile.path);
          }
        } catch (_) {
          // The fresh owner will detect the missing guard on its next
          // heartbeat retry; do not remove a lock that may be active.
        }
        return;
      }
      await quarantine.delete();
    } catch (_) {
      // Another waiter already reclaimed or released the guard.
    }
  }

  Future<void> _releaseGuard(File guardFile, String token) async {
    try {
      if (!await guardFile.exists()) return;
      final current = await guardFile.readAsString();
      if (current.trim() == token) {
        await guardFile.delete();
      }
    } catch (_) {
      // Best effort release; stale guards are reclaimed by the next run.
    }
  }
}
