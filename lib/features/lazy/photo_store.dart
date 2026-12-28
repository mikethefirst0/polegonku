import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:path_provider/path_provider.dart';

/// Хранилище фотодневника: файлы `<documents>/photo_diary/<epochMs>.jpg`.
/// Время съёмки берётся из имени файла, поэтому отдельная база не нужна.
class PhotoDiary {
  static Future<Directory> dir() async {
    final docs = await getApplicationDocumentsDirectory();
    final dir = Directory(
      '${docs.path}${Platform.pathSeparator}${LazyData.photoDirName}',
    );
    if (!await dir.exists()) await dir.create(recursive: true);
    return dir;
  }

  static DateTime? timeOf(File f) {
    final name = f.uri.pathSegments.last.split('.').first;
    final ms = int.tryParse(name);
    return ms == null ? null : DateTime.fromMillisecondsSinceEpoch(ms);
  }

  /// Все фото, новые сверху.
  static Future<List<File>> list() async {
    final files =
        (await dir())
            .listSync()
            .whereType<File>()
            .where((f) => timeOf(f) != null)
            .toList()
          ..sort((a, b) => timeOf(b)!.compareTo(timeOf(a)!));
    return files;
  }

  /// Снимает или выбирает фото и кладёт его в дневник. False — если отменено.
  static Future<bool> capture(ImageSource source) async {
    final picked = await ImagePicker().pickImage(
      source: source,
      maxWidth: 1600,
      imageQuality: 80,
    );
    if (picked == null) return false;
    return _store(picked);
  }

  static Future<bool> _store(XFile picked) async {
    final ms = DateTime.now().millisecondsSinceEpoch;
    final target = '${(await dir()).path}${Platform.pathSeparator}$ms.jpg';
    await File(picked.path).copy(target);
    LazyData.notifyChanged();
    return true;
  }

  /// Забирает снимок, который Android выбросил, убив приложение ради памяти,
  /// пока была открыта камера. image_picker держит такой результат до первого
  /// запроса на следующем запуске; без него фото пропадает.
  ///
  /// Только Android копит потерянный результат, на остальных платформах
  /// спрашивать нечего. Никогда не бросает: false — если фото не нашлось
  /// или сохранить его не удалось.
  static Future<bool> recoverLost() async {
    if (defaultTargetPlatform != TargetPlatform.android) return false;
    try {
      final lost = await ImagePicker().retrieveLostData();
      final file = lost.file;
      if (file == null || lost.type != RetrieveType.image) return false;
      return await _store(file);
    } catch (_) {
      return false;
    }
  }

  /// Сколько фото сделано в день [day]; 0 при любой ошибке доступа.
  static Future<int> countOn(DateTime day) async {
    try {
      return countOnDay([for (final f in await list()) timeOf(f)!], day);
    } catch (_) {
      return 0;
    }
  }
}

/// Заметка к фото: что это было и насколько сытно. Оба поля необязательны.
class PhotoNote {
  final String text;

  /// Сытость после еды, 1–[fullnessCount]; null — не отмечена.
  final int? fullness;
  const PhotoNote({this.text = '', this.fullness});

  bool get isEmpty => text.trim().isEmpty && fullness == null;

  Map<String, Object> toJson() => {
    if (text.trim().isNotEmpty) 't': text.trim(),
    if (fullness != null) 'f': fullness!,
  };

  static PhotoNote? fromJson(Object? j) {
    if (j is! Map) return null;
    final t = j['t'];
    final f = j['f'];
    final note = PhotoNote(
      text: t is String ? t : '',
      fullness: f is int && f >= 1 && f <= fullnessCount ? f : null,
    );
    return note.isEmpty ? null : note;
  }
}

/// Шкала описывает ощущение, а не оценивает человека.
const fullnessCount = 5;

/// Локализованные подписи шкалы сытости 1–[fullnessCount].
List<String> fullnessLabels(S s) => [
  s.lazyPhotoFullnessHungry,
  s.lazyPhotoFullnessLight,
  s.lazyPhotoFullnessRight,
  s.lazyPhotoFullnessFull,
  s.lazyPhotoFullnessTooMuch,
];

/// Ключ заметки — имя файла фото без расширения (время съёмки в мс).
String photoKey(File f) => f.uri.pathSegments.last.split('.').first;

Map<String, PhotoNote> photoNotesFromJson(Object? raw) => {
  if (raw is Map)
    for (final e in raw.entries)
      if (PhotoNote.fromJson(e.value) case final note?) '${e.key}': note,
};

/// Заметки к фото: один JSON-файл рядом с папкой фотодневника.
class PhotoNotes {
  static Future<File> _file() async {
    final docs = await getApplicationDocumentsDirectory();
    return File(
      '${docs.path}${Platform.pathSeparator}${LazyData.photoNotesFile}',
    );
  }

  static Future<Map<String, PhotoNote>> load() async {
    try {
      final f = await _file();
      if (!await f.exists()) return {};
      return photoNotesFromJson(jsonDecode(await f.readAsString()));
    } catch (_) {
      return {};
    }
  }

  /// Записывает все заметки целиком; пустые пропускаются.
  static Future<void> saveAll(Map<String, PhotoNote> all) async {
    try {
      final f = await _file();
      await LazyData.queued(f.path, () async {
        await LazyData.writeAtomic(
          f,
          jsonEncode({
            for (final e in all.entries)
              if (!e.value.isEmpty) e.key: e.value.toJson(),
          }),
        );
      });
    } catch (_) {
      // Заметка не сохранилась — фото при этом остаётся на месте.
    }
  }
}

int countOnDay(List<DateTime> times, DateTime day) => times
    .where(
      (t) => t.year == day.year && t.month == day.month && t.day == day.day,
    )
    .length;
