import 'dart:io';

import 'package:opennutritracker/core/utils/backup/backup_schedule.dart';
import 'package:path_provider/path_provider.dart';

enum BackupFailureCode {
  permissionLost,
  folderMissing,
  storageFull,
  writeFailed,
  archiveFailed,
  noProfile,
  scheduleFailed;

  /// Reads a code from the stored schedule; an unknown name means the write
  /// itself failed, which is the safest message for the user.
  static BackupFailureCode ofStored(String raw) {
    for (final code in values) {
      if (code.name == raw) return code;
    }
    return writeFailed;
  }
}

class BackupFailure implements Exception {
  const BackupFailure(this.code, {this.message});

  final BackupFailureCode code;
  final String? message;

  @override
  String toString() => 'BackupFailure(${code.name})';
}

/// Reference to a user-selected backup folder as stored in schedule state.
class BackupFolderRef {
  const BackupFolderRef({
    required this.kind,
    required this.id,
    required this.label,
  });

  final String kind;
  final String id;
  final String label;
}

/// Injectable abstraction over the platform folder picker and file access.
abstract class BackupDestination {
  String get kind;

  /// Lets the user pick a folder. Returns `null` when the picker is cancelled.
  Future<BackupFolderRef?> pickFolder();

  /// Verifies access to a saved folder and refreshes stale platform data.
  Future<BackupFolderRef> checkFolder(BackupFolderRef folder);

  /// Lists file names with the app's backup prefix in [folder].
  Future<List<String>> listOwnFiles(BackupFolderRef folder);

  /// Streams [source] into [folder] as [fileName] via a `.part` file.
  Future<void> writeArchive({
    required BackupFolderRef folder,
    required File source,
    required String fileName,
  });

  /// Deletes one app-owned file from [folder].
  Future<void> deleteFile(BackupFolderRef folder, String fileName);
}

bool isOwnBackupFileName(String name) {
  return name.startsWith(BackupSchedule.filePrefix) &&
      !name.contains('/') &&
      !name.contains('\\') &&
      !name.contains('..');
}

/// Destination used on platforms where folder access is not supported.
class UnavailableBackupDestination implements BackupDestination {
  const UnavailableBackupDestination();

  @override
  String get kind => 'unavailable';

  @override
  Future<BackupFolderRef?> pickFolder() async {
    throw const BackupFailure(BackupFailureCode.folderMissing);
  }

  @override
  Future<BackupFolderRef> checkFolder(BackupFolderRef folder) async {
    throw const BackupFailure(BackupFailureCode.folderMissing);
  }

  @override
  Future<List<String>> listOwnFiles(BackupFolderRef folder) async {
    throw const BackupFailure(BackupFailureCode.folderMissing);
  }

  @override
  Future<void> writeArchive({
    required BackupFolderRef folder,
    required File source,
    required String fileName,
  }) async {
    throw const BackupFailure(BackupFailureCode.folderMissing);
  }

  @override
  Future<void> deleteFile(BackupFolderRef folder, String fileName) async {
    throw const BackupFailure(BackupFailureCode.folderMissing);
  }
}

/// Local cache directory where ZIP archives are staged before copying.
class BackupStaging {
  BackupStaging({Future<Directory> Function()? cacheDirectory})
    : _cacheDirectory = cacheDirectory;

  final Future<Directory> Function()? _cacheDirectory;
  int _sequence = 0;

  Future<Directory> directory() async {
    final provider = _cacheDirectory ?? getTemporaryDirectory;
    final cache = await provider();
    final dir = Directory(
      '${cache.path}${Platform.pathSeparator}backup_staging',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  Future<File> createArchiveFile(DateTime now) async {
    final dir = await directory();
    final name =
        'staging-${now.toUtc().microsecondsSinceEpoch}-${_sequence++}.zip';
    return File('${dir.path}${Platform.pathSeparator}$name');
  }

  Future<void> cleanupOldFiles(
    DateTime now, {
    Duration maxAge = const Duration(days: 1),
  }) async {
    try {
      final dir = await directory();
      final cutoff = now.toUtc().subtract(maxAge);
      await for (final entity in dir.list()) {
        if (entity is! File) continue;
        try {
          final modified = await entity.lastModified();
          if (modified.toUtc().isBefore(cutoff)) {
            await entity.delete();
          }
        } catch (_) {
          // Skip files that are still being written.
        }
      }
    } catch (_) {
      // Staging cleanup must not prevent a backup from running.
    }
  }

  Future<void> deleteQuietly(File file) async {
    try {
      if (await file.exists()) await file.delete();
    } catch (_) {
      // Best effort cleanup.
    }
  }
}
