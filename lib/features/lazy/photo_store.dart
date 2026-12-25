import 'dart:io';

import 'package:image_picker/image_picker.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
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
    final ms = DateTime.now().millisecondsSinceEpoch;
    final target = '${(await dir()).path}${Platform.pathSeparator}$ms.jpg';
    await File(picked.path).copy(target);
    LazyData.notifyChanged();
    return true;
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

int countOnDay(List<DateTime> times, DateTime day) => times
    .where(
      (t) => t.year == day.year && t.month == day.month && t.day == day.day,
    )
    .length;
