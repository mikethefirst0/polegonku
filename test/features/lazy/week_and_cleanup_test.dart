import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/features/lazy/week_summary.dart';

void main() {
  group('week summary', () {
    final wed = DateTime(2026, 12, 23, 15); // среда, неделя с 21 по 27 декабря
    test('counts only the current Monday-to-Sunday week', () {
      final w = WeekSummary.of(
        now: wed,
        weighIns: [
          DateTime(2026, 12, 20, 8), // прошлое воскресенье
          DateTime(2026, 12, 21, 8),
          DateTime(2026, 12, 21, 9), // второй замер в тот же день
          DateTime(2026, 12, 23, 8),
        ],
        photos: [
          DateTime(2026, 12, 21, 0, 0),
          DateTime(2026, 12, 27, 23, 59),
          DateTime(2026, 12, 28, 0, 0), // следующий понедельник
        ],
        checkIns: [DateTime(2026, 12, 22, 13)],
        habitDays: 2,
      );
      expect(w.weighIns, 2);
      expect(w.photos, 2);
      expect(w.checkIns, 1);
      expect(w.habitDays, 2);
      expect(w.isEmpty, isFalse);
    });
    test('an empty week is reported as empty', () {
      final w = WeekSummary.of(
        now: wed,
        weighIns: const [],
        photos: const [],
        checkIns: const [],
        habitDays: 0,
      );
      expect(w.isEmpty, isTrue);
    });
  });

  group('delete all', () {
    late Directory root;
    setUp(() => root = Directory.systemTemp.createTempSync('lazy_data_test'));
    tearDown(() {
      if (root.existsSync()) root.deleteSync(recursive: true);
    });

    test('removes photos, check-ins and settings, keeps other files', () async {
      final sep = Platform.pathSeparator;
      final photos = Directory('${root.path}$sep${LazyData.photoDirName}')
        ..createSync();
      File('${photos.path}${sep}1.jpg').writeAsStringSync('x');
      final checkIns = File('${root.path}$sep${LazyData.checkInsFile}')
        ..writeAsStringSync('[]');
      final settings = File('${root.path}$sep${LazyData.settingsFile}')
        ..writeAsStringSync('{}');
      final other = File('${root.path}${sep}other.txt')
        ..writeAsStringSync('keep');

      var notified = 0;
      void listener() => notified++;
      LazyData.changed.addListener(listener);
      addTearDown(() => LazyData.changed.removeListener(listener));

      expect(await LazyData.clearAll(inRoot: root), isTrue);
      expect(photos.existsSync(), isFalse);
      expect(checkIns.existsSync(), isFalse);
      expect(settings.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
      expect(notified, 1);
    });

    test('nothing to delete is still a success', () async {
      expect(await LazyData.clearAll(inRoot: root), isTrue);
    });
  });
}
