import 'package:flutter/foundation.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule_store.dart';
import 'package:opennutritracker/core/utils/backup/scheduled_backup_service.dart';

enum _BackupOperation { enable, runNow, disable }

/// Presentation state for the scheduled backup settings screen.
class ScheduledBackupController extends ChangeNotifier {
  ScheduledBackupController({
    required ScheduledBackupService service,
    required BackupScheduleStore store,
    required BackupDestination destination,
  }) : _service = service,
       _store = store,
       _destination = destination;

  final ScheduledBackupService _service;
  final BackupScheduleStore _store;
  final BackupDestination _destination;

  BackupSchedule _schedule = const BackupSchedule();
  bool _loading = true;
  bool _busy = false;
  _BackupOperation? _operation;
  BackupFailureCode? _operationError;

  BackupSchedule get schedule => _schedule;
  bool get loading => _loading;
  bool get busy => _busy;
  bool get savingCopy => _busy && _operation == _BackupOperation.runNow;

  BackupFailureCode? get errorCode {
    if (_operationError != null) return _operationError;
    if (!_schedule.enabled) return null;
    final raw = _schedule.lastErrorCode;
    if (raw == null) return null;
    for (final code in BackupFailureCode.values) {
      if (code.name == raw) return code;
    }
    return BackupFailureCode.writeFailed;
  }

  bool get folderUnavailable {
    final code = errorCode;
    return code == BackupFailureCode.permissionLost ||
        code == BackupFailureCode.folderMissing;
  }

  Future<void> load() async {
    _loading = true;
    notifyListeners();
    try {
      _schedule = await _store.read();
      _operationError = null;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  Future<void> pickAndEnable() async {
    if (_busy) return;
    _busy = true;
    _operation = _BackupOperation.enable;
    _operationError = null;
    notifyListeners();
    try {
      final folder = await _destination.pickFolder();
      if (folder != null) {
        await _service.enable(folder);
      }
    } on BackupFailure catch (failure) {
      _operationError = failure.code;
    } catch (_) {
      _operationError = BackupFailureCode.scheduleFailed;
    } finally {
      _operation = null;
      await _refreshSchedule();
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> runNow() async {
    if (_busy) return;
    _busy = true;
    _operation = _BackupOperation.runNow;
    _operationError = null;
    notifyListeners();
    try {
      final result = await _service.runNow();
      _schedule = result.schedule;
      if (result.outcome == ScheduledBackupOutcome.failure) {
        _operationError = result.failure?.code;
      }
    } on BackupFailure catch (failure) {
      _operationError = failure.code;
    } catch (_) {
      _operationError = BackupFailureCode.writeFailed;
    } finally {
      _operation = null;
      await _refreshSchedule();
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> disable() async {
    if (_busy) return;
    _busy = true;
    _operation = _BackupOperation.disable;
    _operationError = null;
    notifyListeners();
    try {
      _schedule = await _service.disable();
    } on BackupFailure catch (failure) {
      _operationError = failure.code;
    } catch (_) {
      _operationError = BackupFailureCode.writeFailed;
    } finally {
      _operation = null;
      await _refreshSchedule();
      _busy = false;
      notifyListeners();
    }
  }

  Future<void> _refreshSchedule() async {
    try {
      _schedule = await _store.read();
    } catch (_) {
      // Keep the state returned by the service when the store is unreadable.
    }
  }
}
