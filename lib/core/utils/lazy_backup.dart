import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';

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
    var added = 0;
    try {
      final root = inRoot ?? await LazyData.root();
      final sep = Platform.pathSeparator;
      for (final name in _jsonFiles) {
        final file = File('${root.path}$sep$name');
        if (!await file.exists()) continue;
        final bytes = await file.readAsBytes();
        archive.addFile(ArchiveFile('$prefix$name', bytes.length, bytes));
        added++;
      }
      final photoDir = Directory('${root.path}$sep${LazyData.photoDirName}');
      if (await photoDir.exists()) {
        final photos =
            photoDir
                .listSync()
                .whereType<File>()
                .where((f) => _photoName.hasMatch(f.uri.pathSegments.last))
                .toList()
              ..sort((a, b) => _stamp(b).compareTo(_stamp(a)));
        var used = 0;
        for (final photo in photos) {
          final size = await photo.length();
          if (used + size > photoBudget) break;
          final bytes = await photo.readAsBytes();
          archive.addFile(
            ArchiveFile(
              '$prefix${LazyData.photoDirName}/${photo.uri.pathSegments.last}',
              bytes.length,
              bytes,
            ),
          );
          used += size;
          added++;
        }
      }
    } catch (_) {
      // Что успели — то добавили.
    }
    return added;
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
        for (final key in const ['move', 'weighReminder']) {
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
