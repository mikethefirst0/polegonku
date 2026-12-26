import 'dart:convert';
import 'dart:io';

import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:path_provider/path_provider.dart';

/// Целое из сохранённых данных в пределах [min]..[max]; иначе null.
int? storedInt(Object? v, {required int min, required int max}) =>
    v is int && v >= min && v <= max ? v : null;

/// Небольшое локальное хранилище настроек вкладки «Легко» (один JSON-файл).
/// Любая ошибка чтения даёт пустые настройки: вкладка должна работать всегда.
class LazyStore {
  static Future<File> _file() async {
    final d = await getApplicationDocumentsDirectory();
    return File('${d.path}${Platform.pathSeparator}${LazyData.settingsFile}');
  }

  static Future<Map<String, dynamic>> read() async {
    try {
      final f = await _file();
      if (!await f.exists()) return {};
      return jsonDecode(await f.readAsString()) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<void> update(
    void Function(Map<String, dynamic> data) change,
  ) async {
    try {
      final f = await _file();
      await LazyData.queued(f.path, () async {
        final data = await read();
        change(data);
        await LazyData.writeAtomic(f, jsonEncode(data));
      });
    } catch (_) {
      // Настройки не сохранились — не повод ронять экран.
    }
  }
}
