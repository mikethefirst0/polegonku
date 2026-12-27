import 'dart:io';

import 'package:flutter/services.dart';
import 'package:opennutritracker/core/utils/backup/backup_destination.dart';

/// iOS implementation backed by the native `easedown/backup_folder` channel.
class IosBackupDestination implements BackupDestination {
  IosBackupDestination({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel(channelName);

  static const channelName = 'easedown/backup_folder';
  static const kindName = 'ios-bookmark';

  final MethodChannel _channel;

  @override
  String get kind => kindName;

  @override
  Future<BackupFolderRef?> pickFolder() async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'pickFolder',
      );
      if (result == null) return null;
      final id = result['bookmark'] as String?;
      final label = result['label'] as String?;
      if (id == null || id.isEmpty) {
        throw const BackupFailure(BackupFailureCode.writeFailed);
      }
      return BackupFolderRef(kind: kind, id: id, label: label ?? '');
    } on PlatformException catch (error) {
      throw _map(error);
    } on MissingPluginException {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  @override
  Future<BackupFolderRef> checkFolder(BackupFolderRef folder) async {
    try {
      final result = await _channel.invokeMapMethod<String, Object?>(
        'checkFolder',
        {'bookmark': folder.id},
      );
      if (result == null) {
        throw const BackupFailure(BackupFailureCode.folderMissing);
      }
      final id = result['bookmark'] as String?;
      final label = result['label'] as String?;
      return BackupFolderRef(
        kind: kind,
        id: (id == null || id.isEmpty) ? folder.id : id,
        label: (label == null || label.isEmpty) ? folder.label : label,
      );
    } on PlatformException catch (error) {
      throw _map(error);
    } on MissingPluginException {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  @override
  Future<List<String>> listOwnFiles(BackupFolderRef folder) async {
    try {
      final result = await _channel.invokeMethod<List<Object?>>('listFiles', {
        'bookmark': folder.id,
        'prefix': 'easedown-backup-',
      });
      if (result == null) return const [];
      return result.whereType<String>().where(isOwnBackupFileName).toList();
    } on PlatformException catch (error) {
      throw _map(error);
    } on MissingPluginException {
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
    try {
      await _channel.invokeMethod<void>('writeArchive', {
        'bookmark': folder.id,
        'sourcePath': source.path,
        'fileName': fileName,
      });
    } on PlatformException catch (error) {
      throw _map(error);
    } on MissingPluginException {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  @override
  Future<void> deleteFile(BackupFolderRef folder, String fileName) async {
    if (!isOwnBackupFileName(fileName)) return;
    try {
      await _channel.invokeMethod<void>('deleteFile', {
        'bookmark': folder.id,
        'fileName': fileName,
      });
    } on PlatformException catch (error) {
      throw _map(error);
    } on MissingPluginException {
      throw const BackupFailure(BackupFailureCode.writeFailed);
    }
  }

  BackupFailure _map(PlatformException error) {
    switch (error.code) {
      case 'permissionLost':
        return const BackupFailure(BackupFailureCode.permissionLost);
      case 'folderMissing':
        return const BackupFailure(BackupFailureCode.folderMissing);
      case 'storageFull':
        return const BackupFailure(BackupFailureCode.storageFull);
      default:
        return BackupFailure(
          BackupFailureCode.writeFailed,
          message: error.code,
        );
    }
  }
}
