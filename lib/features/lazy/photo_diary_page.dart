import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';

/// Фотодневник без подсчёта калорий: одно касание — одно фото приёма пищи.
/// Хранение — в [PhotoDiary].
class PhotoDiaryPage extends StatefulWidget {
  const PhotoDiaryPage({super.key});

  @override
  State<PhotoDiaryPage> createState() => _PhotoDiaryPageState();
}

class _PhotoDiaryPageState extends State<PhotoDiaryPage> {
  List<File> _photos = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final files = await PhotoDiary.list();
    if (mounted) setState(() => _photos = files);
  }

  Future<void> _add(ImageSource source) async {
    if (await PhotoDiary.capture(source)) await _load();
  }

  Future<void> _delete(File f) async {
    await f.delete();
    LazyData.notifyChanged();
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final byDay = <String, List<File>>{};
    final fmt = DateFormat.MMMMEEEEd();
    for (final f in _photos) {
      byDay.putIfAbsent(fmt.format(PhotoDiary.timeOf(f)!), () => []).add(f);
    }
    return Scaffold(
      appBar: AppBar(title: const Text('Фотодневник еды')),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _add(ImageSource.camera),
        icon: const Icon(Icons.photo_camera),
        label: const Text('Снять еду'),
      ),
      body: _photos.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Text(
                      'Просто фотографируйте всё, что едите. Считать ничего не нужно: сама фиксация помогает замечать привычки.',
                      textAlign: TextAlign.center,
                    ),
                    const SizedBox(height: 12),
                    TextButton.icon(
                      onPressed: () => _add(ImageSource.gallery),
                      icon: const Icon(Icons.photo_library),
                      label: const Text('Выбрать из галереи'),
                    ),
                  ],
                ),
              ),
            )
          : ListView(
              padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
              children: [
                for (final e in byDay.entries) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    child: Text(
                      '${e.key} · ${e.value.length} фото',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                  ),
                  GridView.count(
                    crossAxisCount: 3,
                    shrinkWrap: true,
                    physics: const NeverScrollableScrollPhysics(),
                    mainAxisSpacing: 6,
                    crossAxisSpacing: 6,
                    children: [
                      for (final f in e.value)
                        GestureDetector(
                          onTap: () => Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => _PhotoView(file: f),
                            ),
                          ),
                          onLongPress: () => _confirmDelete(f),
                          child: Stack(
                            fit: StackFit.expand,
                            children: [
                              ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: Image.file(
                                  f,
                                  fit: BoxFit.cover,
                                  cacheWidth: 400,
                                ),
                              ),
                              Positioned(
                                left: 4,
                                bottom: 4,
                                child: Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 4,
                                    vertical: 1,
                                  ),
                                  color: Colors.black54,
                                  child: Text(
                                    DateFormat.Hm().format(
                                      PhotoDiary.timeOf(f)!,
                                    ),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ],
              ],
            ),
    );
  }

  Future<void> _confirmDelete(File f) async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: const Text('Удалить фото?'),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: const Text('Отмена'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: const Text('Удалить'),
          ),
        ],
      ),
    );
    if (ok == true) await _delete(f);
  }
}

class _PhotoView extends StatelessWidget {
  final File file;
  const _PhotoView({required this.file});

  @override
  Widget build(BuildContext context) {
    final at = PhotoDiary.timeOf(file);
    return Scaffold(
      backgroundColor: Colors.black,
      appBar: AppBar(
        backgroundColor: Colors.black,
        foregroundColor: Colors.white,
        title: Text(at == null ? '' : DateFormat('d MMMM, HH:mm').format(at)),
      ),
      body: Center(
        child: InteractiveViewer(maxScale: 5, child: Image.file(file)),
      ),
    );
  }
}
