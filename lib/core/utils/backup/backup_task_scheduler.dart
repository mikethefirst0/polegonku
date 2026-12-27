import 'package:flutter/foundation.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:workmanager/workmanager.dart';

/// Name of the single WorkManager job that performs scheduled backups.
const String backupTaskUniqueName = 'easedown-scheduled-backup';

/// Background task identifier registered with iOS `BGTaskScheduler`.
///
/// It must also be listed in `BGTaskSchedulerPermittedIdentifiers` in the iOS
/// `Info.plist`.
const String iosBackupTaskIdentifier =
    'com.opennutritracker.ont.opennutritracker.backup';

/// Abstraction over the small subset of WorkManager used by the backup
/// scheduler so scheduling decisions can be tested without platform channels.
abstract class BackupWorkManagerGateway {
  Future<void> registerPeriodicTask({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required Duration initialDelay,
    required Constraints constraints,
    required ExistingPeriodicWorkPolicy existingWorkPolicy,
  });

  Future<void> registerProcessingTask({
    required String uniqueName,
    required String taskName,
    required Duration initialDelay,
    required Constraints constraints,
  });

  Future<void> cancelByUniqueName(String uniqueName);
}

class WorkManagerGateway implements BackupWorkManagerGateway {
  WorkManagerGateway({Workmanager? workmanager})
    : _workmanager = workmanager ?? Workmanager();

  final Workmanager _workmanager;

  @override
  Future<void> registerPeriodicTask({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required Duration initialDelay,
    required Constraints constraints,
    required ExistingPeriodicWorkPolicy existingWorkPolicy,
  }) {
    return _workmanager.registerPeriodicTask(
      uniqueName,
      taskName,
      frequency: frequency,
      initialDelay: initialDelay,
      constraints: constraints,
      existingWorkPolicy: existingWorkPolicy,
    );
  }

  @override
  Future<void> registerProcessingTask({
    required String uniqueName,
    required String taskName,
    required Duration initialDelay,
    required Constraints constraints,
  }) {
    return _workmanager.registerProcessingTask(
      uniqueName,
      taskName,
      initialDelay: initialDelay,
      constraints: constraints,
    );
  }

  @override
  Future<void> cancelByUniqueName(String uniqueName) {
    return _workmanager.cancelByUniqueName(uniqueName);
  }
}

abstract class BackupTaskScheduler {
  /// Schedules the next backup according to [schedule].
  Future<void> schedule(BackupSchedule schedule);

  /// Updates the scheduled task after a run changed the schedule state.
  Future<void> reconcileAfterRun(BackupSchedule schedule);

  /// Removes any pending background backup task.
  Future<void> cancel();
}

/// Uses a weekly periodic WorkManager task on Android and a one-off
/// `BGProcessingTask` rescheduled after each run on iOS.
class WorkManagerBackupTaskScheduler implements BackupTaskScheduler {
  WorkManagerBackupTaskScheduler({
    TargetPlatform? platform,
    BackupWorkManagerGateway? gateway,
    DateTime Function()? clock,
  }) : _platform = platform ?? defaultTargetPlatform,
       _gateway = gateway ?? WorkManagerGateway(),
       _clock = clock ?? DateTime.now;

  final TargetPlatform _platform;
  final BackupWorkManagerGateway _gateway;
  final DateTime Function() _clock;

  bool get _isAndroid => _platform == TargetPlatform.android;
  bool get _isIOS => _platform == TargetPlatform.iOS;

  String get _uniqueName =>
      _isIOS ? iosBackupTaskIdentifier : backupTaskUniqueName;

  Duration _initialDelay(BackupSchedule schedule) {
    final due = nextBackupDueAt(schedule);
    if (due == null) return BackupSchedule.interval;
    final now = _clock().toUtc();
    if (!due.isAfter(now)) return Duration.zero;
    return due.difference(now);
  }

  Constraints get _constraints =>
      Constraints(requiresStorageNotLow: true, requiresBatteryNotLow: true);

  @override
  Future<void> schedule(BackupSchedule schedule) async {
    if (!schedule.enabled || !schedule.hasDestination) return;
    final delay = _initialDelay(schedule);
    if (_isAndroid) {
      await _gateway.registerPeriodicTask(
        uniqueName: backupTaskUniqueName,
        taskName: backupTaskUniqueName,
        frequency: BackupSchedule.interval,
        initialDelay: delay,
        constraints: _constraints,
        existingWorkPolicy: ExistingPeriodicWorkPolicy.update,
      );
    } else if (_isIOS) {
      await _gateway.registerProcessingTask(
        uniqueName: iosBackupTaskIdentifier,
        taskName: backupTaskUniqueName,
        initialDelay: delay,
        constraints: _constraints,
      );
    }
  }

  @override
  Future<void> reconcileAfterRun(BackupSchedule state) {
    return schedule(state);
  }

  @override
  Future<void> cancel() async {
    if (!_isAndroid && !_isIOS) return;
    await _gateway.cancelByUniqueName(_uniqueName);
  }
}

/// No-op scheduler used on platforms without WorkManager support and in tests.
class NoopBackupTaskScheduler implements BackupTaskScheduler {
  const NoopBackupTaskScheduler();

  @override
  Future<void> schedule(BackupSchedule schedule) async {}

  @override
  Future<void> reconcileAfterRun(BackupSchedule schedule) async {}

  @override
  Future<void> cancel() async {}
}
