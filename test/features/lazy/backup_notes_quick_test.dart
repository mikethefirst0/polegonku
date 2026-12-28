import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/lazy_backup.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/features/lazy/photo_diary_page.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';
import 'package:opennutritracker/features/lazy/quick_flows.dart';

import 'l10n_harness.dart';

Directory _temp() {
  final dir = Directory.systemTemp.createTempSync('lazy_backup_test');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

File _file(Directory root, String name) =>
    File('${root.path}${Platform.pathSeparator}$name');

File _photo(Directory root, String name) {
  final dir = Directory(
    '${root.path}${Platform.pathSeparator}${LazyData.photoDirName}',
  )..createSync(recursive: true);
  return File('${dir.path}${Platform.pathSeparator}$name');
}

ArchiveFile _entry(String name, List<int> bytes) =>
    ArchiveFile(name, bytes.length, bytes);

ArchiveFile _json(String name, Object? value) =>
    _entry(name, utf8.encode(jsonEncode(value)));

/// Все файлы под [root] относительными путями с прямой косой чертой.
Set<String> _tree(Directory root) => {
  for (final e in root.listSync(recursive: true))
    if (e is File) e.path.substring(root.path.length + 1).replaceAll(r'\', '/'),
};

void main() {
  group('lazy backup', () {
    test('survives a trip through a real zip', () async {
      final from = _temp();
      final to = _temp();
      final checkIns = [
        {'at': '2026-12-20T13:00:00.000', 'h': 2, 'r': 'Голод'},
        {'at': '2026-12-21T19:30:00.000', 'h': 4, 'r': 'Голод'},
      ];
      final settings = {
        'habit': {'id': 'walk'},
        'plans': ['evening', 'stress'],
        'waist': [
          {'at': '2026-12-01', 'cm': 96.5},
        ],
      };
      final notes = {
        '1766480000000': {'t': 'Обед в столовой', 'f': 3},
      };
      _file(
        from,
        LazyData.checkInsFile,
      ).writeAsStringSync(jsonEncode(checkIns));
      _file(
        from,
        LazyData.settingsFile,
      ).writeAsStringSync(jsonEncode(settings));
      _file(from, LazyData.photoNotesFile).writeAsStringSync(jsonEncode(notes));
      _photo(from, '1766480000000.jpg').writeAsBytesSync([1, 2, 3, 4]);
      _photo(from, '1766490000000.jpg').writeAsBytesSync([9, 8, 7]);

      final archive = Archive();
      expect(await LazyBackup.addTo(archive, inRoot: from), 5);
      final decoded = ZipDecoder().decodeBytes(ZipEncoder().encode(archive));
      expect(await LazyBackup.restoreFrom(decoded, inRoot: to), 5);

      expect(_tree(to), _tree(from));
      expect(
        jsonDecode(_file(to, LazyData.checkInsFile).readAsStringSync()),
        checkIns,
      );
      expect(
        jsonDecode(_file(to, LazyData.settingsFile).readAsStringSync()),
        settings,
      );
      expect(
        jsonDecode(_file(to, LazyData.photoNotesFile).readAsStringSync()),
        notes,
      );
      expect(_photo(to, '1766480000000.jpg').readAsBytesSync(), [1, 2, 3, 4]);
      expect(_photo(to, '1766490000000.jpg').readAsBytesSync(), [9, 8, 7]);
    });

    test('nothing to back up adds nothing', () async {
      final archive = Archive();
      expect(await LazyBackup.addTo(archive, inRoot: _temp()), 0);
      expect(archive.files, isEmpty);
    });

    test('never writes outside its own files', () async {
      final outer = _temp();
      final root = Directory('${outer.path}${Platform.pathSeparator}docs')
        ..createSync();
      final archive = Archive()
        ..addFile(_json('lazy/../evil.json', {'a': 1}))
        ..addFile(_json('lazy/other.json', {'a': 1}))
        ..addFile(_json('lazy/sub/lazy_settings.json', {'a': 1}))
        ..addFile(_entry('lazy/photo_diary/../../evil.jpg', [1]))
        ..addFile(_entry('lazy/photo_diary/../1.jpg', [1]))
        ..addFile(_entry('lazy/photo_diary/abc.jpg', [1]))
        ..addFile(_entry('lazy/photo_diary/1.jpg.exe', [1]))
        ..addFile(_entry('lazy/photo_diary/sub/1.jpg', [1]))
        ..addFile(_entry(r'lazy/photo_diary/..\1.jpg', [1]))
        ..addFile(_entry('lazy/other_dir/1.jpg', [1]))
        // Вне префикса — это дело основной части импорта, не нашей.
        ..addFile(_json('hunger_checkins.json', []));
      expect(await LazyBackup.restoreFrom(archive, inRoot: root), 0);
      expect(_tree(outer), isEmpty);
    });

    test('a broken entry does not stop the rest', () async {
      final root = _temp();
      final archive = Archive()
        ..addFile(_entry('lazy/${LazyData.checkInsFile}', utf8.encode('{oops')))
        ..addFile(_json('lazy/${LazyData.settingsFile}', ['not', 'a', 'map']))
        ..addFile(
          _json('lazy/${LazyData.photoNotesFile}', {
            '5': {'f': 2},
          }),
        );
      expect(await LazyBackup.restoreFrom(archive, inRoot: root), 1);
      expect(_tree(root), {LazyData.photoNotesFile});
    });

    test('check-ins and notes merge with what is already here', () async {
      final root = _temp();
      _file(root, LazyData.checkInsFile).writeAsStringSync(
        jsonEncode([
          {'at': '2026-12-22T10:00:00.000', 'h': 1, 'r': 'Голод'},
          {'at': '2026-12-20T13:00:00.000', 'h': 2, 'r': 'Голод'},
        ]),
      );
      _file(root, LazyData.photoNotesFile).writeAsStringSync(
        jsonEncode({
          '1': {'t': 'здесь'},
          '2': {'t': 'старое'},
        }),
      );
      final archive = Archive()
        ..addFile(
          _json('lazy/${LazyData.checkInsFile}', [
            {'at': '2026-12-20T13:00:00.000', 'h': 2, 'r': 'Голод'},
            {'at': '2026-12-21T09:00:00.000', 'h': 5, 'r': 'Голод'},
            {'at': '2026-12-23T08:00:00.000', 'r': 'Стресс'},
            'мусор',
          ]),
        )
        ..addFile(
          _json('lazy/${LazyData.photoNotesFile}', {
            '2': {'t': 'из архива'},
            '3': {'f': 4},
          }),
        );
      expect(await LazyBackup.restoreFrom(archive, inRoot: root), 2);
      final merged =
          jsonDecode(_file(root, LazyData.checkInsFile).readAsStringSync())
              as List;
      expect(
        [for (final m in merged) (m as Map)['at']],
        [
          '2026-12-20T13:00:00.000',
          '2026-12-21T09:00:00.000',
          '2026-12-22T10:00:00.000',
        ],
      );
      expect(
        jsonDecode(_file(root, LazyData.photoNotesFile).readAsStringSync()),
        {
          '1': {'t': 'здесь'},
          '2': {'t': 'из архива'},
          '3': {'f': 4},
        },
      );
    });

    test('reminders stay as this device has them', () async {
      Future<Map> restore(Map? here) async {
        final root = _temp();
        if (here != null) {
          _file(
            root,
            LazyData.settingsFile,
          ).writeAsStringSync(jsonEncode(here));
        }
        final archive = Archive()
          ..addFile(
            _json('lazy/${LazyData.settingsFile}', {
              'habit': {'id': 'water'},
              'move': {'on': true, 'from': 9, 'to': 18},
              'weighReminder': {'on': true, 'hour': 7},
              'habitReminder': {'on': true, 'h': 20, 'm': 30},
              'waterReminder': {'on': true, 'h': 12, 'm': 0},
            }),
          );
        expect(await LazyBackup.restoreFrom(archive, inRoot: root), 1);
        return jsonDecode(_file(root, LazyData.settingsFile).readAsStringSync())
            as Map;
      }

      // Новое устройство: уведомления не запланированы — переключатели
      // приходят выключенными, остальные поля сохраняются.
      final fresh = await restore(null);
      expect(fresh['habit'], {'id': 'water'});
      expect(fresh['move'], {'on': false, 'from': 9, 'to': 18});
      expect(fresh['weighReminder'], {'on': false, 'hour': 7});
      expect(fresh['habitReminder'], {'on': false, 'h': 20, 'm': 30});
      expect(fresh['waterReminder'], {'on': false, 'h': 12, 'm': 0});

      // Здесь уже настроено иначе — это и остаётся.
      final kept = await restore({
        'habit': {'id': 'walk'},
        'move': {'on': true, 'from': 10, 'to': 20},
        'habitReminder': {'on': true, 'h': 7, 'm': 15},
        'waterReminder': {'on': true, 'h': 15, 'm': 45},
      });
      expect(kept['habit'], {'id': 'water'});
      expect(kept['move'], {'on': true, 'from': 10, 'to': 20});
      expect(kept['weighReminder'], {'on': false, 'hour': 7});
      expect(kept['habitReminder'], {'on': true, 'h': 7, 'm': 15});
      expect(kept['waterReminder'], {'on': true, 'h': 15, 'm': 45});
    });

    test('photos are taken newest first until the budget runs out', () async {
      final root = _temp();
      _photo(root, '100.jpg').writeAsBytesSync(List.filled(40, 1));
      _photo(root, '300.jpg').writeAsBytesSync(List.filled(40, 3));
      _photo(root, '200.jpg').writeAsBytesSync(List.filled(40, 2));
      _photo(root, 'notes.txt').writeAsStringSync('не фото');
      final archive = Archive();
      expect(await LazyBackup.addTo(archive, inRoot: root, photoBudget: 90), 2);
      expect(
        [for (final f in archive.files) f.name],
        ['lazy/photo_diary/300.jpg', 'lazy/photo_diary/200.jpg'],
      );
    });
  });

  group('photo notes', () {
    test('only meaningful fields are stored', () {
      expect(const PhotoNote().isEmpty, isTrue);
      expect(const PhotoNote(text: '   ').isEmpty, isTrue);
      expect(const PhotoNote(text: ' суп ', fullness: 3).toJson(), {
        't': 'суп',
        'f': 3,
      });
      expect(const PhotoNote(fullness: 5).toJson(), {'f': 5});
    });

    test('bad stored values are dropped, not trusted', () {
      final notes = photoNotesFromJson({
        '1': {'t': 'суп', 'f': 3},
        '2': {'f': 9},
        '3': {'t': 7, 'f': 'много'},
        '4': 'строка',
        '5': {'f': 1},
      });
      expect(notes.keys, ['1', '5']);
      expect(notes['1']!.text, 'суп');
      expect(notes['1']!.fullness, 3);
      expect(notes['5']!.fullness, 1);
      expect(photoNotesFromJson('мусор'), isEmpty);
      expect(photoNotesFromJson(null), isEmpty);
    });

    test('a note is keyed by the photo timestamp', () {
      expect(
        photoKey(File('/x/photo_diary/1766480000000.jpg')),
        '1766480000000',
      );
    });
  });

  group('quick actions', () {
    test('only the two known addresses are actions', () {
      expect(quickActionOf(Uri.parse('polegonku://photo')), QuickAction.photo);
      expect(
        quickActionOf(Uri.parse('polegonku://weight')),
        QuickAction.weight,
      );
      expect(quickActionOf(Uri.parse('polegonku://delete-all')), isNull);
      expect(quickActionOf(Uri.parse('https://photo')), isNull);
      expect(quickActionOf(Uri.parse('polegonku:photo')), isNull);
      expect(quickActionOf(null), isNull);
    });

    test('the widget is not consulted under test', () {
      expect(QuickActions.supported, isFalse);
    });
  });

  group('photo view', () {
    Future<List<PhotoNote?>> pump(
      WidgetTester tester, {
      PhotoNote? note,
    }) async {
      final changes = <PhotoNote?>[];
      await tester.pumpWidget(
        lazyApp(
          home: PhotoViewPage(
            file: File('missing/1766480000000.jpg'),
            note: note,
            onChanged: changes.add,
          ),
        ),
      );
      await tester.pump();
      return changes;
    }

    testWidgets('satiety and text are reported as they change', (tester) async {
      final changes = await pump(tester);
      await tester.tap(find.text('В самый раз'));
      await tester.pump();
      expect(changes.last!.fullness, 3);
      await tester.enterText(find.byType(TextField), 'Борщ');
      expect(changes.last!.text, 'Борщ');
      expect(changes.last!.fullness, 3);
      // Повторное нажатие снимает отметку; без текста заметки больше нет.
      await tester.tap(find.text('В самый раз'));
      await tester.pump();
      expect(changes.last!.fullness, isNull);
      await tester.enterText(find.byType(TextField), '');
      expect(changes.last, isNull);
    });

    testWidgets('an existing note is shown', (tester) async {
      await pump(tester, note: const PhotoNote(text: 'Каша', fullness: 4));
      expect(find.text('Каша'), findsOneWidget);
      final chip = tester.widget<ChoiceChip>(
        find.widgetWithText(ChoiceChip, 'Плотно'),
      );
      expect(chip.selected, isTrue);
    });

    for (final (size, scale) in [
      (const Size(320, 480), 2.0),
      (const Size(320, 568), 1.3),
      (const Size(411, 860), 1.0),
      (const Size(800, 360), 1.3),
    ]) {
      testWidgets('fits $size at text scale $scale', (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        addTearDown(tester.view.reset);
        await tester.pumpWidget(
          lazyApp(
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: TextScaler.linear(scale)),
              child: child!,
            ),
            home: PhotoViewPage(
              file: File('missing/1766480000000.jpg'),
              note: const PhotoNote(
                text: 'Длинная заметка о том, что это было и где именно',
                fullness: 5,
              ),
              onChanged: (_) {},
            ),
          ),
        );
        await tester.pump();
        expect(tester.takeException(), isNull);
      });
    }
  });
}
