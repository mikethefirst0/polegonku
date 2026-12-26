import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path_provider/path_provider.dart';

/// Файлы вкладки «Легко», которые лежат рядом с базой, а не в ней:
/// фото еды, отметки голода и настройки (привычка недели, напоминания).
/// Имена собраны здесь, чтобы «удалить все данные» знало о каждом из них.
class LazyData {
  static const photoDirName = 'photo_diary';
  static const checkInsFile = 'hunger_checkins.json';
  static const settingsFile = 'lazy_settings.json';
  static const photoNotesFile = 'photo_notes.json';

  static final _queues = <String, Future<void>>{};

  /// Выполняет [job] после всех ранее поставленных заданий для [path].
  /// Ошибка одного задания не останавливает очередь.
  static Future<T> queued<T>(String path, Future<T> Function() job) {
    final previous = _queues[path] ?? Future<void>.value();
    final result = previous.then((_) => job());
    _queues[path] = result.then((_) {}, onError: (_) {});
    return result;
  }

  /// Пишет [text] во временный файл рядом и переименовывает его в [target]:
  /// после сбоя на диске лежит либо старое содержимое, либо новое целиком.
  static Future<void> writeAtomic(File target, String text) async {
    final tmp = File('${target.path}.tmp');
    await tmp.writeAsString(text, flush: true);
    await tmp.rename(target.path);
  }

  /// Срабатывает, когда данные вкладки изменились где-то ещё (новое фото
  /// через кнопку «+», отметка голода, переход на вкладку), чтобы вкладка
  /// перечитала их.
  static final changed = ValueNotifier<int>(0);

  static void notifyChanged() => changed.value++;

  static Future<Directory> root() => getApplicationDocumentsDirectory();

  /// Удаляет все файлы вкладки. Никогда не бросает исключение: сбой здесь
  /// не должен мешать удалению остальных данных. Возвращает false, если
  /// хотя бы один файл удалить не удалось.
  static Future<bool> clearAll({Directory? inRoot}) async {
    var ok = true;
    try {
      final dir = inRoot ?? await root();
      final sep = Platform.pathSeparator;
      final targets = <FileSystemEntity>[
        Directory('${dir.path}$sep$photoDirName'),
        File('${dir.path}$sep$checkInsFile'),
        File('${dir.path}$sep$settingsFile'),
        File('${dir.path}$sep$photoNotesFile'),
      ];
      for (final target in targets) {
        try {
          if (await target.exists()) await target.delete(recursive: true);
        } catch (_) {
          ok = false;
        }
      }
    } catch (_) {
      ok = false;
    }
    notifyChanged();
    return ok;
  }
}
