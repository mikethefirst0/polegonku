import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/features/lazy/measurements.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/generated/l10n.dart';

import 'l10n_harness.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');

final _older = WaistEntry(DateTime(2026, 11, 1), 99);
final _newer = WaistEntry(DateTime(2026, 12, 20), 96.5);

/// Идентификатор кнопки удаления строки истории: он зависит только от даты,
/// а не от языка интерфейса.
String _deleteId(WaistEntry e) => 'waist-history-delete-${dayKey(e.date)}';

Directory _tempDocs() {
  final docs = Directory.systemTemp.createTempSync('waist_delete_test');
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

File _settingsFile(Directory docs) =>
    File('${docs.path}${Platform.pathSeparator}${LazyData.settingsFile}');

Map<String, dynamic> _settings(Directory docs) {
  final f = _settingsFile(docs);
  if (!f.existsSync()) return {};
  return jsonDecode(f.readAsStringSync()) as Map<String, dynamic>;
}

void _writeSettings(Directory docs, Map<String, dynamic> data) {
  _settingsFile(docs).writeAsStringSync(jsonEncode(data));
}

/// Дни, которые сейчас лежат в файле настроек под ключом `waist`.
List<String> _storedDays(Directory docs) => [
  for (final j in (_settings(docs)['waist'] as List? ?? const []))
    '${(j as Map)['d']}',
];

/// Сохранение и чтение идут через реальный диск, поэтому чередуем реальное
/// время и кадры — одного `runAsync` не хватает.
Future<void> _settleDiskIo(WidgetTester tester, {int cycles = 30}) async {
  for (var i = 0; i < cycles; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
}

Widget _card({
  required List<WaistEntry> entries,
  ValueChanged<WaistEntry>? onDelete,
}) => Scaffold(
  body: SingleChildScrollView(
    child: WaistCard(
      entries: entries,
      heightCm: 170,
      onAdd: () {},
      onDelete: onDelete,
    ),
  ),
);

Widget _textScale2(BuildContext context, Widget? child) => MediaQuery(
  data: MediaQuery.of(context).copyWith(textScaler: const TextScaler.linear(2)),
  child: child!,
);

/// Экран «Замеры» на высоком окне, чтобы карточка талии с историей целиком
/// помещалась без прокрутки.
Future<void> _pumpMeasurements(
  WidgetTester tester, {
  Locale locale = const Locale('ru'),
}) async {
  tester.view.physicalSize = const Size(411, 1600);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    lazyApp(locale: locale, home: const MeasurementsPage()),
  );
  await _settleDiskIo(tester);
}

/// Снимает экран и даёт таймеру снекбара истечь, чтобы тест не оставил
/// висящих таймеров.
Future<void> _closeScreen(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.pumpWidget(const SizedBox());
  await tester.pump(const Duration(seconds: 5));
  expect(tester.takeException(), isNull);
}

void main() {
  group('removeWaist', () {
    test('removes only the matching day and keeps the order', () {
      final items = [
        WaistEntry(DateTime(2026, 11, 1, 9), 99),
        WaistEntry(DateTime(2026, 12, 1, 9), 98),
        WaistEntry(DateTime(2026, 12, 20, 9), 96.5),
      ];
      // Другой час того же дня — тот же замер.
      final next = removeWaist(
        items,
        WaistEntry(DateTime(2026, 12, 1, 21), 98),
      );
      expect([for (final e in next) e.cm], [99, 96.5]);
      expect(
        [for (final e in next) dayKey(e.date)],
        ['2026-11-01', '2026-12-20'],
      );
      // Исходный список не меняется.
      expect(items, hasLength(3));
    });

    test('leaves the list as it was when the day is not there', () {
      final items = [WaistEntry(DateTime(2026, 12, 1), 98)];
      final next = removeWaist(items, WaistEntry(DateTime(2026, 12, 2), 97));
      expect(next, hasLength(1));
      expect(next.single.cm, 98);
    });

    test('deleting the only entry leaves an empty list', () {
      final items = [WaistEntry(DateTime(2026, 12, 1), 98)];
      expect(
        removeWaist(items, WaistEntry(DateTime(2026, 12, 1), 98)),
        isEmpty,
      );
    });

    test('returning a deleted entry puts it back in date order', () {
      final items = [
        WaistEntry(DateTime(2026, 11, 1), 99),
        WaistEntry(DateTime(2026, 12, 1), 98),
        WaistEntry(DateTime(2026, 12, 20), 96.5),
      ];
      for (final removed in items) {
        final restored = addWaist(removeWaist(items, removed), removed);
        expect([for (final e in restored) e.cm], [for (final e in items) e.cm]);
        expect(
          [for (final e in restored) dayKey(e.date)],
          [for (final e in items) dayKey(e.date)],
        );
      }
    });
  });

  group('WaistCard delete', () {
    testWidgets('shows no delete button until deletion is wired', (
      tester,
    ) async {
      await tester.pumpWidget(lazyApp(home: _card(entries: [_older, _newer])));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.bySemanticsIdentifier(_deleteId(_older)), findsNothing);
      expect(find.bySemanticsIdentifier(_deleteId(_newer)), findsNothing);
    });

    testWidgets('each history row deletes its own day', (tester) async {
      final deleted = <WaistEntry>[];
      await tester.pumpWidget(
        lazyApp(
          home: _card(entries: [_older, _newer], onDelete: deleted.add),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      await tester.tap(find.bySemanticsIdentifier(_deleteId(_older)));
      expect(deleted, hasLength(1));
      expect(deleted.single.date, _older.date);
      expect(deleted.single.cm, 99);

      await tester.tap(find.bySemanticsIdentifier(_deleteId(_newer)));
      expect(deleted, hasLength(2));
      expect(deleted.last.cm, 96.5);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a single measurement can be deleted too', (tester) async {
      final deleted = <WaistEntry>[];
      await tester.pumpWidget(
        lazyApp(
          home: _card(entries: [_newer], onDelete: deleted.add),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('История'), findsOneWidget);
      await tester.tap(find.bySemanticsIdentifier(_deleteId(_newer)));
      expect(deleted, hasLength(1));
      expect(deleted.single.cm, 96.5);
    });

    testWidgets('gives the delete button a full 48 dp target', (tester) async {
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(entries: [_older, _newer], onDelete: (_) {}),
        ),
      );
      await tester.pumpAndSettle();

      for (final e in [_older, _newer]) {
        final size = tester.getSize(find.bySemanticsIdentifier(_deleteId(e)));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(size.width, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('names the delete button in both languages', (tester) async {
      final ru = lookupS(const Locale('ru'));
      final en = lookupS(const Locale('en'));
      expect(ru.lazyWaistDelete, 'Удалить замер');
      expect(en.lazyWaistDelete, 'Delete measurement');

      await tester.pumpWidget(
        lazyApp(
          home: _card(entries: [_newer], onDelete: (_) {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip(ru.lazyWaistDelete), findsOneWidget);
      expect(find.byTooltip(en.lazyWaistDelete), findsNothing);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _card(entries: [_newer], onDelete: (_) {}),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.byTooltip(en.lazyWaistDelete), findsOneWidget);
      expect(find.byTooltip(ru.lazyWaistDelete), findsNothing);
    });

    testWidgets('keeps the delete icon readable in both themes', (
      tester,
    ) async {
      for (final palette in [AppPalette.light, AppPalette.dark]) {
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            theme: buildAppTheme(palette),
            home: _card(entries: [_newer], onDelete: (_) {}),
          ),
        );
        await tester.pumpAndSettle();

        final icon = tester.widget<Icon>(find.byIcon(Icons.delete_outline));
        expect(icon.color, palette.textMuted);
        expect(
          _contrast(icon.color!, palette.surface),
          greaterThanOrEqualTo(3.0),
        );
      }
    });

    testWidgets('history rows with delete fit 320 px at 200% text', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final locale in const [Locale('en'), Locale('ru')]) {
        await tester.pumpWidget(
          lazyApp(
            locale: locale,
            builder: _textScale2,
            home: _card(entries: [_older, _newer], onDelete: (_) {}),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      }
    });
  });

  group('MeasurementsPage delete', () {
    testWidgets('deleting a row persists it and undo brings it back', (
      tester,
    ) async {
      final ru = lookupS(const Locale('ru'));
      final docs = _tempDocs();
      _serveDocuments(docs);
      _writeSettings(docs, {
        'waist': [
          {'d': dayKey(_older.date), 'cm': 99.0},
          {'d': dayKey(_newer.date), 'cm': 96.5},
        ],
      });

      await _pumpMeasurements(tester);
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));

      await tester.tap(find.bySemanticsIdentifier(_deleteId(_older)));
      await tester.pump();
      await _settleDiskIo(tester);

      // Замер исчез и с экрана, и из файла.
      expect(_storedDays(docs), [dayKey(_newer.date)]);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
      expect(find.bySemanticsIdentifier(_deleteId(_older)), findsNothing);
      expect(find.text(ru.lazyWaistDeleted), findsOneWidget);
      expect(find.text(ru.lazyWaistUndo), findsOneWidget);

      await tester.pumpAndSettle();
      await tester.tap(find.text(ru.lazyWaistUndo));
      await tester.pump();
      await _settleDiskIo(tester);

      // Возврат восстанавливает и список, и порядок по датам.
      expect(_storedDays(docs), [dayKey(_older.date), dayKey(_newer.date)]);
      expect(find.byIcon(Icons.delete_outline), findsNWidgets(2));
      expect(find.bySemanticsIdentifier(_deleteId(_older)), findsOneWidget);
      await _closeScreen(tester);
    });

    testWidgets('deleting the only measurement shows the hint, undo restores', (
      tester,
    ) async {
      final ru = lookupS(const Locale('ru'));
      final docs = _tempDocs();
      _serveDocuments(docs);
      _writeSettings(docs, {
        'waist': [
          {'d': dayKey(_newer.date), 'cm': 96.5},
        ],
      });

      await _pumpMeasurements(tester);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier(_deleteId(_newer)));
      await tester.pump();
      await _settleDiskIo(tester);

      expect(_storedDays(docs), isEmpty);
      expect(find.text('История'), findsNothing);
      expect(find.byIcon(Icons.delete_outline), findsNothing);
      expect(find.text(ru.lazyWaistEmptyHint), findsOneWidget);
      expect(find.text(ru.lazyWaistDeleted), findsOneWidget);

      await tester.pumpAndSettle();
      await tester.tap(find.text(ru.lazyWaistUndo));
      await tester.pump();
      await _settleDiskIo(tester);

      expect(_storedDays(docs), [dayKey(_newer.date)]);
      expect(find.text('История'), findsOneWidget);
      expect(find.byIcon(Icons.delete_outline), findsOneWidget);
      expect(find.bySemanticsIdentifier(_deleteId(_newer)), findsOneWidget);
      expect(find.text(ru.lazyWaistEmptyHint), findsNothing);
      await _closeScreen(tester);
    });

    testWidgets('delete and undo speak English', (tester) async {
      final en = lookupS(const Locale('en'));
      final docs = _tempDocs();
      _serveDocuments(docs);
      _writeSettings(docs, {
        'waist': [
          {'d': dayKey(_older.date), 'cm': 99.0},
          {'d': dayKey(_newer.date), 'cm': 96.5},
        ],
      });

      await _pumpMeasurements(tester, locale: const Locale('en'));

      await tester.tap(find.bySemanticsIdentifier(_deleteId(_newer)));
      await tester.pump();
      await _settleDiskIo(tester);

      expect(_storedDays(docs), [dayKey(_older.date)]);
      expect(find.text(en.lazyWaistDeleted), findsOneWidget);
      expect(find.text(en.lazyWaistUndo), findsOneWidget);
      expect(find.byTooltip(en.lazyWaistDelete), findsOneWidget);

      await tester.pumpAndSettle();
      await tester.tap(find.text(en.lazyWaistUndo));
      await tester.pump();
      await _settleDiskIo(tester);

      expect(_storedDays(docs), [dayKey(_older.date), dayKey(_newer.date)]);
      await _closeScreen(tester);
    });
  });
}
