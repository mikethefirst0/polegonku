import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/features/lazy/quick_flows.dart';
import 'package:opennutritracker/features/lazy/trend_chart.dart';
import 'package:opennutritracker/features/lazy/weight_trend.dart';
import 'package:opennutritracker/generated/l10n.dart';

import 'l10n_harness.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');
const _imagePicker = MethodChannel('plugins.flutter.io/image_picker');

Widget _photoHost(Locale locale) => lazyApp(
  locale: locale,
  home: Scaffold(
    body: Builder(
      builder: (context) => Center(
        child: FilledButton(
          onPressed: () => quickPhotoFlow(context),
          child: const Text('shoot'),
        ),
      ),
    ),
  ),
);

Directory _tempDocs() {
  final docs = Directory.systemTemp.createTempSync('quick_flows_test');
  addTearDown(() {
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });
  return docs;
}

/// Подменяет path_provider так, чтобы документами была папка [docs].
void _serveDocuments(Directory docs) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(
    _pathProvider,
    (call) async =>
        call.method == 'getApplicationDocumentsDirectory' ? docs.path : null,
  );
  addTearDown(() => messenger.setMockMethodCallHandler(_pathProvider, null));
}

/// Подменяет канал image_picker: [handler] отвечает на вызов `pickImage`.
void _servePicker(Future<Object?> Function(MethodCall call) handler) {
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  messenger.setMockMethodCallHandler(_imagePicker, handler);
  addTearDown(() => messenger.setMockMethodCallHandler(_imagePicker, null));
}

/// Сохранение фото и чтение счётчика идут через реальный диск, поэтому
/// чередуем реальное время и кадры — одного `runAsync` не хватает.
Future<void> _settleDiskIo(WidgetTester tester, {int cycles = 12}) async {
  for (var i = 0; i < cycles; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

List<TrendPoint> _points() => [
  TrendPoint(DateTime(2026, 12, 1), 82, 82),
  TrendPoint(DateTime(2026, 12, 10), 81.5, 81.8),
  TrendPoint(DateTime(2026, 12, 20), 81, 81.4),
];

void main() {
  group('quick photo feedback is localized', () {
    testWidgets('a saved photo reports the count in English', (tester) async {
      final docs = _tempDocs();
      final shot = File('${docs.path}${Platform.pathSeparator}shot.jpg')
        ..writeAsBytesSync([1, 2, 3]);
      _serveDocuments(docs);
      _servePicker(
        (call) async => call.method == 'pickImage' ? shot.path : null,
      );

      await tester.pumpWidget(_photoHost(const Locale('en')));
      await tester.tap(find.text('shoot'));
      await _settleDiskIo(tester);

      expect(find.text('In the photo diary today: 1'), findsOneWidget);
      expect(find.text('Фото сохранено. Сегодня: 1'), findsNothing);
      final photos = Directory(
        '${docs.path}${Platform.pathSeparator}${LazyData.photoDirName}',
      );
      expect(photos.listSync().whereType<File>().length, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a saved photo reports the count in Russian', (tester) async {
      final docs = _tempDocs();
      final shot = File('${docs.path}${Platform.pathSeparator}shot.jpg')
        ..writeAsBytesSync([1, 2, 3]);
      _serveDocuments(docs);
      _servePicker(
        (call) async => call.method == 'pickImage' ? shot.path : null,
      );

      await tester.pumpWidget(_photoHost(const Locale('ru')));
      await tester.tap(find.text('shoot'));
      await _settleDiskIo(tester);

      expect(find.text('Сегодня в фотодневнике: 1'), findsOneWidget);
      expect(find.text('In the photo diary today: 1'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a camera failure speaks English', (tester) async {
      _serveDocuments(_tempDocs());
      _servePicker(
        (call) async => throw PlatformException(code: 'camera_access_denied'),
      );

      await tester.pumpWidget(_photoHost(const Locale('en')));
      await tester.tap(find.text('shoot'));
      await _settleDiskIo(tester);

      expect(find.text('Could not open the camera.'), findsOneWidget);
      expect(find.text('Не удалось открыть камеру.'), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a camera failure speaks Russian', (tester) async {
      _serveDocuments(_tempDocs());
      _servePicker(
        (call) async => throw PlatformException(code: 'camera_access_denied'),
      );

      await tester.pumpWidget(_photoHost(const Locale('ru')));
      await tester.tap(find.text('shoot'));
      await _settleDiskIo(tester);

      expect(find.text('Не удалось открыть камеру.'), findsOneWidget);
      expect(find.text('Could not open the camera.'), findsNothing);
      expect(tester.takeException(), isNull);
    });
  });

  group('weight feedback and trend chart label are localized', () {
    test('every string exists in both locales and English has no Cyrillic', () {
      final en = lookupS(const Locale('en'));
      final ru = lookupS(const Locale('ru'));

      expect(en.lazyMovementWeightSavedToast, 'Weight saved.');
      expect(ru.lazyMovementWeightSavedToast, 'Вес записан.');
      expect(en.lazyMovementWeightSaveFailedToast, 'Could not save weight.');
      expect(ru.lazyMovementWeightSaveFailedToast, 'Не удалось записать вес.');
      expect(en.lazyQuickPhotoCameraFailed, 'Could not open the camera.');
      expect(ru.lazyQuickPhotoCameraFailed, 'Не удалось открыть камеру.');
      expect(
        en.lazyTrendChartSemantics,
        'Weight trend chart for the last 60 days',
      );
      expect(
        ru.lazyTrendChartSemantics,
        'График тренда веса за последние 60 дней',
      );

      final cyrillic = RegExp(r'[А-Яа-яЁё]');
      for (final text in [
        en.lazyMovementWeightSavedToast,
        en.lazyMovementWeightSaveFailedToast,
        en.lazyQuickPhotoCameraFailed,
        en.lazyTrendChartSemantics,
        en.lazyQuickPhotoCount(3),
      ]) {
        expect(cyrillic.hasMatch(text), isFalse, reason: text);
      }
    });

    testWidgets('the trend chart speaks the active locale', (tester) async {
      final handle = tester.ensureSemantics();

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: Scaffold(body: TrendChart(points: _points())),
        ),
      );
      await tester.pump();
      expect(
        tester.getSemantics(find.byType(TrendChart)).label,
        'Weight trend chart for the last 60 days',
      );
      expect(
        find.bySemanticsLabel('График тренда веса за последние 60 дней'),
        findsNothing,
      );

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: Scaffold(body: TrendChart(points: _points())),
        ),
      );
      await tester.pump();
      expect(
        tester.getSemantics(find.byType(TrendChart)).label,
        'График тренда веса за последние 60 дней',
      );
      expect(
        find.bySemanticsLabel('Weight trend chart for the last 60 days'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
      handle.dispose();
    });
  });
}
