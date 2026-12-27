import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_task_scheduler.dart';
import 'package:workmanager/workmanager.dart';

class _Call {
  final String method;
  final Map<String, Object?> args;
  const _Call(this.method, this.args);
}

class _FakeGateway implements BackupWorkManagerGateway {
  final calls = <_Call>[];
  Object? error;

  @override
  Future<void> registerPeriodicTask({
    required String uniqueName,
    required String taskName,
    required Duration frequency,
    required Duration initialDelay,
    required Constraints constraints,
    required ExistingPeriodicWorkPolicy existingWorkPolicy,
  }) async {
    if (error != null) throw error!;
    calls.add(
      _Call('periodic', {
        'uniqueName': uniqueName,
        'taskName': taskName,
        'frequency': frequency,
        'initialDelay': initialDelay,
        'constraints': constraints,
        'policy': existingWorkPolicy,
      }),
    );
  }

  @override
  Future<void> registerProcessingTask({
    required String uniqueName,
    required String taskName,
    required Duration initialDelay,
    required Constraints constraints,
  }) async {
    if (error != null) throw error!;
    calls.add(
      _Call('processing', {
        'uniqueName': uniqueName,
        'taskName': taskName,
        'initialDelay': initialDelay,
        'constraints': constraints,
      }),
    );
  }

  @override
  Future<void> cancelByUniqueName(String uniqueName) async {
    if (error != null) throw error!;
    calls.add(_Call('cancel', {'uniqueName': uniqueName}));
  }
}

void main() {
  final clock = DateTime.utc(2026, 4, 1, 12);
  final schedule = BackupSchedule(
    enabled: true,
    enabledAt: clock,
    destinationKind: 'fake',
    destinationId: 'folder',
  );

  test(
    'Android schedules one updated weekly task with due delay and constraints',
    () async {
      final gateway = _FakeGateway();
      final scheduler = WorkManagerBackupTaskScheduler(
        platform: TargetPlatform.android,
        gateway: gateway,
        clock: () => clock,
      );
      await scheduler.schedule(schedule);
      expect(gateway.calls, hasLength(1));
      final call = gateway.calls.single;
      expect(call.method, 'periodic');
      expect(call.args['uniqueName'], backupTaskUniqueName);
      expect(call.args['taskName'], backupTaskUniqueName);
      expect(call.args['frequency'], const Duration(days: 7));
      expect(call.args['initialDelay'], const Duration(days: 7));
      expect(call.args['policy'], ExistingPeriodicWorkPolicy.update);
      final constraints = call.args['constraints'] as Constraints;
      expect(constraints.requiresStorageNotLow, isTrue);
      expect(constraints.requiresBatteryNotLow, isTrue);
    },
  );

  test('Android delays until next due after a recent success', () async {
    final gateway = _FakeGateway();
    final scheduler = WorkManagerBackupTaskScheduler(
      platform: TargetPlatform.android,
      gateway: gateway,
      clock: () => clock,
    );
    final recentSuccess = clock.subtract(const Duration(days: 5));
    await scheduler.schedule(schedule.copyWith(lastSuccessAt: recentSuccess));
    expect(gateway.calls.single.args['initialDelay'], const Duration(days: 2));
  });

  test(
    'iOS schedules a one-off processing task with the bundle identifier',
    () async {
      final gateway = _FakeGateway();
      final scheduler = WorkManagerBackupTaskScheduler(
        platform: TargetPlatform.iOS,
        gateway: gateway,
        clock: () => clock,
      );
      await scheduler.schedule(schedule);
      final call = gateway.calls.single;
      expect(call.method, 'processing');
      expect(call.args['uniqueName'], iosBackupTaskIdentifier);
      expect(call.args['taskName'], backupTaskUniqueName);
      expect(call.args['initialDelay'], const Duration(days: 7));
      final constraints = call.args['constraints'] as Constraints;
      expect(constraints.requiresStorageNotLow, isTrue);
      expect(constraints.requiresBatteryNotLow, isTrue);
    },
  );

  test(
    'reconcile updates the same unique task without cancel or duplicates',
    () async {
      final gateway = _FakeGateway();
      final scheduler = WorkManagerBackupTaskScheduler(
        platform: TargetPlatform.android,
        gateway: gateway,
        clock: () => clock,
      );
      await scheduler.reconcileAfterRun(schedule);
      await scheduler.reconcileAfterRun(
        schedule.copyWith(lastSuccessAt: clock),
      );
      expect(gateway.calls, hasLength(2));
      expect(gateway.calls.map((c) => c.method), everyElement('periodic'));
      expect(gateway.calls.map((c) => c.args['uniqueName']).toSet(), {
        backupTaskUniqueName,
      });
      expect(gateway.calls.first.args['initialDelay'], const Duration(days: 7));
      expect(gateway.calls.last.args['initialDelay'], const Duration(days: 7));
    },
  );

  test(
    'cancel removes the platform task and non-mobile platforms are no-ops',
    () async {
      final androidGateway = _FakeGateway();
      await WorkManagerBackupTaskScheduler(
        platform: TargetPlatform.android,
        gateway: androidGateway,
      ).cancel();
      expect(androidGateway.calls.single.method, 'cancel');
      expect(
        androidGateway.calls.single.args['uniqueName'],
        backupTaskUniqueName,
      );

      final iosGateway = _FakeGateway();
      await WorkManagerBackupTaskScheduler(
        platform: TargetPlatform.iOS,
        gateway: iosGateway,
      ).cancel();
      expect(
        iosGateway.calls.single.args['uniqueName'],
        iosBackupTaskIdentifier,
      );

      final linuxGateway = _FakeGateway();
      final linux = WorkManagerBackupTaskScheduler(
        platform: TargetPlatform.linux,
        gateway: linuxGateway,
      );
      await linux.schedule(schedule);
      await linux.reconcileAfterRun(schedule);
      await linux.cancel();
      expect(linuxGateway.calls, isEmpty);
    },
  );

  test('disabled or folderless schedule is not registered', () async {
    final gateway = _FakeGateway();
    final scheduler = WorkManagerBackupTaskScheduler(
      platform: TargetPlatform.android,
      gateway: gateway,
      clock: () => clock,
    );
    await scheduler.schedule(const BackupSchedule());
    await scheduler.schedule(BackupSchedule(enabled: true, enabledAt: clock));
    expect(gateway.calls, isEmpty);
  });

  test('registration errors propagate to the service', () async {
    final gateway = _FakeGateway()..error = StateError('scheduler unavailable');
    final scheduler = WorkManagerBackupTaskScheduler(
      platform: TargetPlatform.android,
      gateway: gateway,
      clock: () => clock,
    );
    await expectLater(scheduler.schedule(schedule), throwsStateError);
    await expectLater(scheduler.cancel(), throwsStateError);
  });
}
