import 'dart:io';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:intl/intl.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';
import 'package:opennutritracker/generated/l10n.dart';

/// Фотодневник без подсчёта калорий: одно касание — одно фото приёма пищи.
/// Хранение — в [PhotoDiary].
class PhotoDiaryPage extends StatefulWidget {
  const PhotoDiaryPage({super.key});

  @override
  State<PhotoDiaryPage> createState() => _PhotoDiaryPageState();
}

class _PhotoDiaryPageState extends State<PhotoDiaryPage> {
  List<File> _photos = [];
  Map<String, PhotoNote> _notes = {};
  bool _loading = true;
  bool _failed = false;
  Future<void> _saving = Future.value();

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final files = await PhotoDiary.list();
      final notes = await PhotoNotes.load();
      if (!mounted) return;
      setState(() {
        _photos = files;
        _notes = notes;
        _loading = false;
        _failed = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  void _retry() {
    setState(() {
      _loading = true;
      _failed = false;
    });
    _load();
  }

  Future<void> _add(ImageSource source) async {
    if (await PhotoDiary.capture(source)) await _load();
  }

  Future<void> _delete(File f) async {
    await f.delete();
    if (!mounted) return;
    _setNote(f, null);
    LazyData.notifyChanged();
    // Ждём записи заметок: иначе _load прочитает старый файл и вернёт
    // удалённую заметку (а на Windows переименование поверх читаемого
    // файла ещё и не пройдёт).
    await _saving;
    await _load();
  }

  void _setNote(File f, PhotoNote? note) {
    final key = photoKey(f);
    setState(() {
      if (note == null) {
        _notes.remove(key);
      } else {
        _notes[key] = note;
      }
    });
    // Записи идут строго по очереди, чтобы быстрый ввод не перемешал их.
    final snapshot = Map.of(_notes);
    _saving = _saving.then((_) => PhotoNotes.saveAll(snapshot));
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final byDay = <String, List<File>>{};
    final fmt = DateFormat.MMMMEEEEd();
    for (final f in _photos) {
      byDay.putIfAbsent(fmt.format(PhotoDiary.timeOf(f)!), () => []).add(f);
    }
    return Scaffold(
      appBar: AppBar(title: Text(s.lazyToolPhotoDiaryTitle)),
      floatingActionButton: Semantics(
        identifier: 'photo-diary-capture',
        child: FloatingActionButton.extended(
          onPressed: () => _add(ImageSource.camera),
          icon: const Icon(Icons.photo_camera),
          label: Text(s.lazyQuickPhotoButton),
        ),
      ),
      body: _buildBody(context, s, byDay),
    );
  }

  Widget _buildBody(BuildContext context, S s, Map<String, List<File>> byDay) {
    if (_loading) {
      return Center(
        child: Semantics(
          label: s.lazyPhotoDiaryLoading,
          child: const CircularProgressIndicator(),
        ),
      );
    }
    if (_failed) {
      return _CenteredMessage(
        icon: Icons.error_outline,
        text: s.lazyPhotoDiaryLoadError,
        action: Semantics(
          identifier: 'photo-diary-retry',
          child: FilledButton.icon(
            style: FilledButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: _retry,
            icon: const Icon(Icons.refresh),
            label: Text(s.lazyMovementRetry),
          ),
        ),
      );
    }
    if (_photos.isEmpty) {
      return _CenteredMessage(
        icon: Icons.photo_camera_outlined,
        text: s.lazyPhotoDiaryEmptyHint,
        action: Semantics(
          identifier: 'photo-diary-gallery',
          child: TextButton.icon(
            style: TextButton.styleFrom(minimumSize: const Size(48, 48)),
            onPressed: () => _add(ImageSource.gallery),
            icon: const Icon(Icons.photo_library),
            label: Text(s.lazyPhotoDiaryGallery),
          ),
        ),
      );
    }
    return Semantics(
      identifier: 'photo-diary-list',
      child: ListView(
        padding: const EdgeInsets.fromLTRB(12, 12, 12, 96),
        children: [
          for (final e in byDay.entries) ...[
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                s.lazyPhotoDiaryDayCount(e.key, e.value.length),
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
                        builder: (_) => PhotoViewPage(
                          file: f,
                          note: _notes[photoKey(f)],
                          onChanged: (note) => _setNote(f, note),
                        ),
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
                            errorBuilder: (_, _, _) => const ColoredBox(
                              color: Colors.black12,
                              child: Icon(Icons.broken_image_outlined),
                            ),
                          ),
                        ),
                        if (_notes.containsKey(photoKey(f)))
                          const Positioned(
                            right: 4,
                            top: 4,
                            child: DecoratedBox(
                              decoration: BoxDecoration(
                                color: Colors.black54,
                                shape: BoxShape.circle,
                              ),
                              child: Padding(
                                padding: EdgeInsets.all(3),
                                child: Icon(
                                  Icons.edit_note,
                                  size: 14,
                                  color: Colors.white,
                                ),
                              ),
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
                              DateFormat.Hm().format(PhotoDiary.timeOf(f)!),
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
    final s = S.of(context);
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        title: Text(s.lazyPhotoDiaryDeleteTitle),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(c, false),
            child: Text(s.lazyMeasurementsCancelLabel),
          ),
          TextButton(
            onPressed: () => Navigator.pop(c, true),
            child: Text(s.lazyPhotoDiaryDeleteAction),
          ),
        ],
      ),
    );
    if (ok == true) await _delete(f);
  }
}

/// Сообщение по центру экрана: иконка, пояснение и кнопка действия.
/// Прокручивается, чтобы крупный шрифт не вытеснял кнопку за край.
class _CenteredMessage extends StatelessWidget {
  final IconData icon;
  final String text;
  final Widget action;
  const _CenteredMessage({
    required this.icon,
    required this.text,
    required this.action,
  });

  @override
  Widget build(BuildContext context) {
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48),
            const SizedBox(height: 12),
            Text(text, textAlign: TextAlign.center),
            const SizedBox(height: 12),
            action,
          ],
        ),
      ),
    );
  }
}

/// Фото на весь экран с необязательной заметкой и отметкой сытости.
class PhotoViewPage extends StatefulWidget {
  final File file;
  final PhotoNote? note;

  /// Вызывается при каждом изменении; null — заметка стала пустой.
  final ValueChanged<PhotoNote?> onChanged;
  const PhotoViewPage({
    super.key,
    required this.file,
    required this.note,
    required this.onChanged,
  });

  @override
  State<PhotoViewPage> createState() => _PhotoViewPageState();
}

class _PhotoViewPageState extends State<PhotoViewPage> {
  late final _text = TextEditingController(text: widget.note?.text ?? '');
  late int? _fullness = widget.note?.fullness;

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  void _emit() {
    final note = PhotoNote(text: _text.text, fullness: _fullness);
    widget.onChanged(note.isEmpty ? null : note);
  }

  @override
  Widget build(BuildContext context) {
    final s = S.of(context);
    final labels = fullnessLabels(s);
    final at = PhotoDiary.timeOf(widget.file);
    // Экран всегда тёмный: так фото не теряется на светлом фоне.
    final dark = ThemeData(
      useMaterial3: true,
      brightness: Brightness.dark,
      colorSchemeSeed: Theme.of(context).colorScheme.primary,
    );
    return Theme(
      data: dark,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          title: Text(at == null ? '' : DateFormat('d MMMM, HH:mm').format(at)),
        ),
        body: SafeArea(
          child: LayoutBuilder(
            builder: (context, box) => Column(
              children: [
                Expanded(
                  child: InteractiveViewer(
                    maxScale: 5,
                    child: Center(
                      child: Image.file(
                        widget.file,
                        errorBuilder: (_, _, _) => const Icon(
                          Icons.broken_image_outlined,
                          color: Colors.white54,
                          size: 48,
                        ),
                      ),
                    ),
                  ),
                ),
                // При крупном шрифте или открытой клавиатуре панель не должна
                // вытеснить фото: она занимает не больше 60 % и прокручивается.
                ConstrainedBox(
                  constraints: BoxConstraints(maxHeight: box.maxHeight * 0.6),
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s.lazyPhotoViewFullnessQuestion,
                          style: dark.textTheme.labelLarge,
                        ),
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 8,
                          runSpacing: 4,
                          children: [
                            for (var i = 0; i < labels.length; i++)
                              Semantics(
                                identifier: 'photo-view-fullness-${i + 1}',
                                child: ChoiceChip(
                                  label: Text(labels[i]),
                                  selected: _fullness == i + 1,
                                  onSelected: (on) {
                                    setState(
                                      () => _fullness = on ? i + 1 : null,
                                    );
                                    _emit();
                                  },
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Semantics(
                          identifier: 'photo-view-note',
                          child: TextField(
                            controller: _text,
                            maxLength: 200,
                            minLines: 1,
                            maxLines: 3,
                            textCapitalization: TextCapitalization.sentences,
                            decoration: InputDecoration(
                              hintText: s.lazyPhotoViewNoteHint,
                              counterText: '',
                              isDense: true,
                            ),
                            onChanged: (_) => _emit(),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
