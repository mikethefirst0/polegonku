import 'dart:io';

import 'package:opennutritracker/core/utils/backup/backup_destination.dart';
import 'package:saf/saf.dart';

/// Android implementation using the Storage Access Framework.
class AndroidSafBackupDestination implements BackupDestination {
  AndroidSafBackupDestination({Saf? saf}) : _saf = saf ?? Saf();

  static const kindName = 'android-saf';

  final Saf _saf;

  @override
  String get kind => kindName;

  @override
  Future<BackupFolderRef?> pickFolder() async {
    try {
      final picked = await _saf.pickDirectory();
      if (picked == null) return null;
      if (!picked.isDir) {
        throw const BackupFailure(BackupFailureCode.writeFailed);
      }
      return BackupFolderRef(kind: kind, id: picked.uri, label: picked.name);
    } on BackupFailure {
      rethrow;
    } on SafException catch (error) {
      throw _map(error);
    } catch (_) {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  @override
  Future<BackupFolderRef> checkFolder(BackupFolderRef folder) async {
    try {
      final info = await _saf.stat(folder.id);
      if (info == null || !info.isDir) {
        throw const BackupFailure(BackupFailureCode.folderMissing);
      }
      return BackupFolderRef(
        kind: kind,
        id: info.uri,
        label: info.name.isNotEmpty ? info.name : folder.label,
      );
    } on BackupFailure {
      rethrow;
    } on SafException catch (error) {
      throw _map(error);
    } catch (_) {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  @override
  Future<List<String>> listOwnFiles(BackupFolderRef folder) async {
    try {
      final entries = await _saf.list(folder.id);
      return entries
          .where((entry) => !entry.isDir)
          .map((entry) => entry.name)
          .where(isOwnBackupFileName)
          .toList();
    } on SafException catch (error) {
      throw _map(error);
    } catch (_) {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  @override
  Future<void> writeArchive({
    required BackupFolderRef folder,
    required File source,
    required String fileName,
  }) async {
    if (!isOwnBackupFileName(fileName)) {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
    final partName = '$fileName.part';
    try {
      final stream = source.openRead();
      await _saf.writeFileStream(
        folder.id,
        partName,
        'application/zip',
        stream,
        overwrite: true,
      );
    } on SafException catch (error) {
      await _deletePartQuietly(folder, partName);
      throw _map(error);
    } catch (error) {
      await _deletePartQuietly(folder, partName);
      if (_isStorageFull(error)) {
        throw const BackupFailure(BackupFailureCode.storageFull);
      }
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }

    try {
      final entries = await _saf.list(folder.id);
      final part = entries
          .where((entry) => !entry.isDir && entry.name == partName)
          .firstOrNull;
      if (part == null) {
        throw const BackupFailure(BackupFailureCode.writeFailed);
      }
      final existing = entries
          .where((entry) => !entry.isDir && entry.name == fileName)
          .firstOrNull;
      if (existing != null) {
        await _saf.delete(part.uri);
        throw const BackupFailure(BackupFailureCode.writeFailed);
      }
      await _saf.rename(part.uri, fileName);
    } on BackupFailure {
      await _deletePartQuietly(folder, partName);
      rethrow;
    } on SafException catch (error) {
      await _deletePartQuietly(folder, partName);
      throw _map(error);
    } catch (_) {
      await _deletePartQuietly(folder, partName);
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  @override
  Future<void> deleteFile(BackupFolderRef folder, String fileName) async {
    if (!isOwnBackupFileName(fileName)) return;
    try {
      final entries = await _saf.list(folder.id);
      for (final entry in entries) {
        if (!entry.isDir && entry.name == fileName) {
          await _saf.delete(entry.uri);
        }
      }
    } on SafException catch (error) {
      throw _map(error);
    } catch (_) {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  Future<void> _deletePartQuietly(
    BackupFolderRef folder,
    String partName,
  ) async {
    try {
      final entries = await _saf.list(folder.id);
      for (final entry in entries) {
        if (!entry.isDir && entry.name == partName) {
          await _saf.delete(entry.uri);
        }
      }
    } catch (_) {
      // Preserve the original failure.
    }
  }

  BackupFailure _map(SafException error) {
    if (error is SafPermissionException) {
      return const BackupFailure(BackupFailureCode.permissionLost);
    }
    if (error is SafNotFoundException) {
      return const BackupFailure(BackupFailureCode.folderMissing);
    }
    if (_isStorageFull(error)) {
      return const BackupFailure(BackupFailureCode.storageFull);
    }
    if (error is SafAlreadyExistsException) {
      return const BackupFailure(BackupFailureCode.writeFailed);
    }
    return const BackupFailure(BackupFailureCode.writeFailed);
  }

  bool _isStorageFull(Object error) {
    final text = error.toString().toLowerCase();
    return text.contains('enospc') ||
        text.contains('no space left') ||
        text.contains('no space') ||
        text.contains('disk full') ||
        text.contains('not enough space') ||
        (error is FileSystemException && error.osError?.errorCode == 28);
  }
}
