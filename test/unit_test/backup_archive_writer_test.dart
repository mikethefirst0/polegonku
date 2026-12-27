import 'dart:convert';
import 'dart:io';

import 'package:archive/archive.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/backup/backup_archive_writer.dart';
import 'package:opennutritracker/core/utils/lazy_backup.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';

class _SpySink implements BackupArchiveSink {
  final bytes = <String, List<int>>{};
  final files = <String, File>{};
  final calls = <String>[];
  bool closed = false;
  bool aborted = false;

  @override
  Future<void> addBytes(String name, List<int> value) async {
    calls.add('bytes:$name');
    bytes[name] = value;
  }

  @override
  Future<void> addFile(String name, File file) async {
    calls.add('file:$name');
    files[name] = file;
  }

  @override
  Future<void> close() async {
    closed = true;
  }

  @override
  Future<void> abort() async {
    aborted = true;
  }
}

void main() {
  late Directory temp;

  setUp(() async {
    temp = await Directory.systemTemp.createTemp('backup_archive_writer_');
  });

  tearDown(() async {
    if (await temp.exists()) await temp.delete(recursive: true);
  });

  test('streams JSON and files into a real readable zip', () async {
    final source = File('${temp.path}/photo.jpg');
    final photoBytes = List<int>.generate(70000, (i) => i % 251);
    await source.writeAsBytes(photoBytes);
    final output = File('${temp.path}/archive.zip');
    final sink = ZipFileSink(output);
    await sink.addBytes('sample.json', utf8.encode('{"ok":true}'));
    await sink.addFile('photos/photo.jpg', source);
    await sink.close();

    final decoded = ZipDecoder().decodeBytes(await output.readAsBytes());
    expect(decoded.files.map((f) => f.name), [
      'sample.json',
      'photos/photo.jpg',
    ]);
    expect(
      utf8.decode(decoded.findFile('sample.json')!.content as List<int>),
      '{"ok":true}',
    );
    expect(
      decoded.findFile('photos/photo.jpg')!.content as List<int>,
      photoBytes,
    );
    expect(await source.exists(), isTrue);
  });

  test('closing twice is safe and writing after close fails', () async {
    final output = File('${temp.path}/closed.zip');
    final sink = ZipFileSink(output);
    await sink.addBytes('a.json', [1]);
    await sink.close();
    await sink.close();
    expect(await output.exists(), isTrue);
    await expectLater(sink.addBytes('b.json', [2]), throwsStateError);
  });

  test('abort removes the partial zip and is idempotent', () async {
    final output = File('${temp.path}/partial.zip');
    final sink = ZipFileSink(output);
    await sink.addBytes('a.json', utf8.encode('x' * 1000));
    await sink.abort();
    expect(await output.exists(), isFalse);
    await sink.abort();
    await sink.close();
    expect(await output.exists(), isFalse);
    await expectLater(sink.addBytes('b.json', [2]), throwsStateError);
  });

  test('failing to add a file removes the partially written archive', () async {
    final output = File('${temp.path}/failed.zip');
    final sink = ZipFileSink(output);
    await sink.addBytes('a.json', utf8.encode('x' * 1000));
    await expectLater(
      sink.addFile('missing.jpg', File('${temp.path}/does-not-exist.jpg')),
      throwsA(anything),
    );
    await sink.close();
    expect(await output.exists(), isFalse);
  });

  test('memory sink rejects writes after close', () async {
    final sink = MemoryArchiveSink();
    await sink.addBytes('a.json', [1, 2]);
    await sink.close();
    expect(sink.archive.files.single.name, 'a.json');
    await expectLater(sink.addBytes('b.json', [3]), throwsStateError);
    await expectLater(
      sink.addFile('b.json', File('${temp.path}/anything')),
      throwsStateError,
    );
  });

  test(
    'lazy backup streams photos and JSON without reading photos into memory',
    () async {
      final root = Directory('${temp.path}/lazy-root')..createSync();
      File('${root.path}/${LazyData.checkInsFile}').writeAsStringSync('[1]');
      File('${root.path}/${LazyData.settingsFile}').writeAsStringSync('{}');
      final photoDir = Directory('${root.path}/${LazyData.photoDirName}')
        ..createSync();
      File('${photoDir.path}/100.jpg').writeAsBytesSync(List.filled(40, 1));
      File('${photoDir.path}/200.jpg').writeAsBytesSync(List.filled(45, 2));
      File('${photoDir.path}/300.jpg').writeAsBytesSync(List.filled(40, 3));
      File('${photoDir.path}/not-a-photo.txt').writeAsStringSync('ignore');

      final spy = _SpySink();
      final result = await LazyBackup.addToSink(
        spy,
        inRoot: root,
        photoBudgetBytes: 90,
      );

      expect(result.includedJsonFiles, 2);
      expect(result.includedPhotos, 2);
      expect(result.omittedPhotos, 1);
      expect(result.includedPhotoBytes, 85);
      expect(result.addedEntries, 4);
      expect(
        spy.bytes.keys,
        unorderedEquals([
          'lazy/${LazyData.checkInsFile}',
          'lazy/${LazyData.settingsFile}',
        ]),
      );
      expect(spy.files.keys.toList(), [
        'lazy/${LazyData.photoDirName}/300.jpg',
        'lazy/${LazyData.photoDirName}/200.jpg',
      ]);
      for (final file in spy.files.values) {
        expect(file.existsSync(), isTrue);
        expect(file.lengthSync(), greaterThan(0));
      }
      expect(spy.calls.where((c) => c.startsWith('bytes:')).length, 2);
      expect(spy.calls.where((c) => c.startsWith('file:')).length, 2);

      final archive = Archive();
      final count = await LazyBackup.addTo(
        archive,
        inRoot: root,
        photoBudget: 90,
      );
      expect(count, 4);
      expect(
        archive.files.map((f) => f.name),
        unorderedEquals([...spy.bytes.keys, ...spy.files.keys]),
      );
      for (final entry in archive.files) {
        final name = entry.name;
        if (name.endsWith('.json')) {
          expect(entry.content as List<int>, spy.bytes[name]);
        } else {
          expect(
            entry.content as List<int>,
            spy.files[name]!.readAsBytesSync(),
          );
        }
      }
    },
  );

  test(
    'lazy backup handles missing root and non-directory photo folder',
    () async {
      final missing = Directory('${temp.path}/missing');
      final result = await LazyBackup.addToSink(_SpySink(), inRoot: missing);
      expect(result.addedEntries, 0);

      final root = Directory('${temp.path}/plain')..createSync();
      File(
        '${root.path}/${LazyData.photoDirName}',
      ).writeAsStringSync('not dir');
      File('${root.path}/${LazyData.settingsFile}').writeAsStringSync('{}');
      final spy = _SpySink();
      final partial = await LazyBackup.addToSink(spy, inRoot: root);
      expect(partial.includedJsonFiles, 1);
      expect(partial.includedPhotos, 0);
      expect(spy.files, isEmpty);
    },
  );
}
