import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:opennutritracker/core/utils/backup/backup_archive_writer.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';

/// Counts produced while copying the «Легко» tab into a backup archive.
class LazyBackupResult {
  const LazyBackupResult({
    this.includedJsonFiles = 0,
    this.includedPhotos = 0,
    this.omittedPhotos = 0,
    this.includedPhotoBytes = 0,
  });

  final int includedJsonFiles;
  final int includedPhotos;
  final int omittedPhotos;
  final int includedPhotoBytes;

  int get addedEntries => includedJsonFiles + includedPhotos;
}

/// Резервная копия файлов вкладки «Легко» внутри общего архива экспорта.
///
/// Всё лежит под префиксом `lazy/`, поэтому остальная часть импорта эти
/// записи не замечает. Ни один метод не бросает исключений: сбой здесь не
/// должен срывать экспорт или импорт основных данных.
class LazyBackup {
  static const prefix = 'lazy/';

  /// Фото добавляются от новых к старым, пока не исчерпан этот объём:
  /// архив собирается в памяти, и год фото целиком в неё не поместится.
  static const photoBudgetBytes = 100 * 1024 * 1024;

  static final _photoName = RegExp(r'^\d{1,16}\.jpg$');

  static const _jsonFiles = [
    LazyData.checkInsFile,
    LazyData.settingsFile,
    LazyData.photoNotesFile,
  ];

  /// Кладёт файлы вкладки в [archive]. Возвращает число добавленных записей.
  static Future<int> addTo(
    Archive archive, {
    Directory? inRoot,
    int photoBudget = photoBudgetBytes,
  }) async {
    final result = await addToSink(
      MemoryArchiveSink(archive),
      inRoot: inRoot,
      photoBudgetBytes: photoBudget,
    );
    return result.addedEntries;
  }

  /// Потоково пишет файлы вкладки в [sink] и возвращает статистику по фото.
  ///
  /// Фото передаются через [BackupArchiveSink.addFile] и не читаются в
  /// память целиком. Порядок и бюджет прежние: новые фото первыми, пока
  /// суммарный размер не превысит [photoBudgetBytes].
  static Future<LazyBackupResult> addToSink(
    BackupArchiveSink sink, {
    Directory? inRoot,
    int photoBudgetBytes = photoBudgetBytes,
  }) async {
    var jsonFiles = 0;
    var includedPhotos = 0;
    var omittedPhotos = 0;
    var includedBytes = 0;
    final Directory root;
    try {
      root = inRoot ?? await LazyData.root();
    } catch (_) {
      return const LazyBackupResult();
    }
    final sep = Platform.pathSeparator;
    for (final name in _jsonFiles) {
      final file = File('${root.path}$sep$name');
      if (!await file.exists()) continue;
      final List<int> bytes;
      try {
        bytes = await file.readAsBytes();
      } catch (_) {
        continue;
      }
      await sink.addBytes('$prefix$name', bytes);
      jsonFiles++;
    }
    final photoDir = Directory('${root.path}$sep${LazyData.photoDirName}');
    if (await photoDir.exists()) {
      final List<File> photos;
      try {
        photos =
            photoDir
                .listSync()
                .whereType<File>()
                .where((f) => _photoName.hasMatch(f.uri.pathSegments.last))
                .toList()
              ..sort((a, b) => _stamp(b).compareTo(_stamp(a)));
      } catch (_) {
        return LazyBackupResult(
          includedJsonFiles: jsonFiles,
          includedPhotos: includedPhotos,
          omittedPhotos: omittedPhotos,
          includedPhotoBytes: includedBytes,
        );
      }
      for (var i = 0; i < photos.length; i++) {
        final photo = photos[i];
        final int size;
        try {
          size = await photo.length();
        } catch (_) {
          omittedPhotos++;
          continue;
        }
        if (includedBytes + size > photoBudgetBytes) {
          omittedPhotos += photos.length - i;
          break;
        }
        await sink.addFile(
          '$prefix${LazyData.photoDirName}/${photo.uri.pathSegments.last}',
          photo,
        );
        includedBytes += size;
        includedPhotos++;
      }
    }
    return LazyBackupResult(
      includedJsonFiles: jsonFiles,
      includedPhotos: includedPhotos,
      omittedPhotos: omittedPhotos,
      includedPhotoBytes: includedBytes,
    );
  }

  static int _stamp(File f) =>
      int.tryParse(f.uri.pathSegments.last.split('.').first) ?? 0;

  /// Восстанавливает файлы вкладки из [archive]. Принимаются только имена
  /// из белого списка, так что запись с `..` в пути попасть на диск не может.
  /// Отметки голода и заметки к фото объединяются с тем, что уже есть на
  /// устройстве; настройки заменяются. Возвращает число восстановленных записей.
  static Future<int> restoreFrom(Archive archive, {Directory? inRoot}) async {
    var restored = 0;
    try {
      final root = inRoot ?? await LazyData.root();
      final sep = Platform.pathSeparator;
      for (final entry in archive.files) {
        if (!entry.isFile || !entry.name.startsWith(prefix)) continue;
        final name = entry.name.substring(prefix.length);
        final bytes = entry.content as List<int>;
        try {
          if (_jsonFiles.contains(name)) {
            final target = File('${root.path}$sep$name');
            final incoming = jsonDecode(utf8.decode(bytes));
            final written = await LazyData.queued(target.path, () async {
              final merged = await _merge(name, target, incoming);
              if (merged == null) return false;
              await LazyData.writeAtomic(target, jsonEncode(merged));
              return true;
            });
            if (!written) continue;
            restored++;
          } else {
            final parts = name.split('/');
            if (parts.length != 2 ||
                parts[0] != LazyData.photoDirName ||
                !_photoName.hasMatch(parts[1])) {
              continue;
            }
            final dir = Directory('${root.path}$sep${LazyData.photoDirName}');
            if (!await dir.exists()) await dir.create(recursive: true);
            await File(
              '${dir.path}$sep${parts[1]}',
            ).writeAsBytes(bytes, flush: true);
            restored++;
          }
        } catch (_) {
          // Битая запись — пропускаем, остальные восстанавливаем.
        }
      }
    } catch (_) {
      // Нет доступа к папке — вкладка останется как была.
    }
    if (restored > 0) LazyData.notifyChanged();
    return restored;
  }

  /// Что записать на диск; null — запись имеет неверную форму.
  static Future<Object?> _merge(
    String name,
    File target,
    Object? incoming,
  ) async {
    Object? current;
    try {
      if (await target.exists()) {
        current = jsonDecode(await target.readAsString());
      }
    } catch (_) {
      current = null;
    }
    switch (name) {
      case LazyData.checkInsFile:
        if (incoming is! List) return null;
        final byTime = <String, Object?>{};
        for (final item in [
          ...?(current is List ? current : null),
          ...incoming,
        ]) {
          final at = item is Map ? item['at'] : null;
          if (item is Map &&
              at is String &&
              DateTime.tryParse(at) != null &&
              item['h'] is int &&
              item['r'] is String) {
            byTime[at] = item;
          }
        }
        final keys = byTime.keys.toList()..sort();
        return [for (final k in keys) byTime[k]];
      case LazyData.photoNotesFile:
        if (incoming is! Map) return null;
        return {...?(current is Map ? current : null), ...incoming};
      default:
        if (incoming is! Map) return null;
        final copy = Map<String, dynamic>.from(incoming);
        // Напоминания — состояние устройства, а не данных: оставляем то,
        // что уже настроено здесь, иначе выключаем, чтобы переключатель
        // не показывал «включено» без запланированных уведомлений.
        for (final key in const [
          'move',
          'weighReminder',
          'habitReminder',
          'waterReminder',
        ]) {
          final here = current is Map ? current[key] : null;
          final there = copy[key];
          if (here is Map) {
            copy[key] = here;
          } else if (there is Map) {
            copy[key] = {...there, 'on': false};
          }
        }
        return copy;
    }
  }
}
