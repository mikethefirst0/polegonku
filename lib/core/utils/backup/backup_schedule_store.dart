import 'dart:convert';
import 'dart:io';

import 'package:logging/logging.dart';
import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:path_provider/path_provider.dart';

/// Stores the scheduled-backup state in the app's private Documents folder.
class BackupScheduleStore {
  BackupScheduleStore({Future<Directory> Function()? documentsDirectory})
    : _documentsDirectory = documentsDirectory;

  static const fileName = 'scheduled_backup.json';
  static const lockFileName = 'scheduled_backup.lock';
  static const lockGuardSuffix = '.guard';
  static const _tempSuffix = '.tmp';

  /// Cross-isolate guard used alongside the OS file lock.
  ///
  /// POSIX advisory locks are process-wide, so foreground and background
  /// isolates in the same process can both acquire them. The guard is created
  /// atomically with an exclusive create instead.
  static File guardFileFor(File lockFile) =>
      File('${lockFile.path}$lockGuardSuffix');

  final Future<Directory> Function()? _documentsDirectory;
  final Logger _log = Logger('BackupScheduleStore');

  Future<Directory> documentsDirectory() async {
    final provider = _documentsDirectory ?? getApplicationDocumentsDirectory;
    final directory = await provider();
    if (!await directory.exists()) {
      await directory.create(recursive: true);
    }
    return directory;
  }

  Future<File> stateFile() async {
    final dir = await documentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}$fileName');
  }

  Future<File> lockFile() async {
    final dir = await documentsDirectory();
    return File('${dir.path}${Platform.pathSeparator}$lockFileName');
  }

  Future<BackupSchedule> read() async {
    final file = await stateFile();
    await _removeStaleTemp(file);
    if (!await file.exists()) return const BackupSchedule();
    try {
      final decoded = jsonDecode(await file.readAsString());
      if (decoded is! Map<String, dynamic>) {
        throw const FormatException('Scheduled backup state is not an object');
      }
      return BackupSchedule.fromJson(decoded);
    } catch (_) {
      _log.warning(
        'Scheduled backup state is unreadable; treating as disabled',
      );
      return const BackupSchedule();
    }
  }

  Future<void> write(BackupSchedule schedule) async {
    final file = await stateFile();
    final temp = File('${file.path}$_tempSuffix');
    final encoded = const JsonEncoder.withIndent(
      '  ',
    ).convert(schedule.toJson());
    await temp.writeAsString(encoded, flush: true);
    try {
      await temp.rename(file.path);
    } on FileSystemException {
      // Windows cannot always replace an existing file with rename.
      if (await file.exists()) await file.delete();
      await temp.rename(file.path);
    }
  }

  Future<void> clear() async {
    final file = await stateFile();
    if (await file.exists()) await file.delete();
    await _removeStaleTemp(file);
  }

  Future<void> removeLockFile() async {
    final file = await lockFile();
    if (await file.exists()) await file.delete();
    final guard = guardFileFor(file);
    if (await guard.exists()) await guard.delete();
  }

  Future<void> _removeStaleTemp(File file) async {
    final temp = File('${file.path}$_tempSuffix');
    try {
      if (await temp.exists()) await temp.delete();
    } catch (_) {
      // A concurrent writer may hold the temp file; it will be cleaned next
      // time.
    }
  }
}
