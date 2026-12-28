import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/lazy/hunger_checkin.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../helpers/fake_notification_platform.dart';
import 'l10n_harness.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');
const _pauseNotificationId = 95;

Directory _tempDocs() {
  final docs = Directory.systemTemp.createTempSync('hunger_pause_test');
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

/// Время в будущем относительно системных часов: плагин уведомлений не
/// принимает расписание в прошлом.
DateTime _baseNow() {
  final t = DateTime.now().add(const Duration(hours: 1));
  return DateTime(t.year, t.month, t.day, t.hour, t.minute, t.second);
}

FakeNotificationPlatform _installPlatform() {
  final platform = FakeNotificationPlatform()..install();
  addTearDown(platform.uninstall);
  return platform;
}

void _registerNotifications(NotificationService service) {
  locator.registerSingleton<NotificationService>(service);
  addTearDown(locator.reset);
}

/// Запускает паузу на экране чек-ина при нулевой шкале голода.
Future<void> _startPause(WidgetTester tester, String startLabel) async {
  await tester.drag(find.byType(Slider), const Offset(-600, 0));
  await tester.pump();
  await tester.tap(find.text(startLabel));
  await tester.pump();
}

bool _hasCyrillic(String text) => RegExp('[А-Яа-яЁё]').hasMatch(text);

class _NoPermissionService extends NotificationService {
  int cancels = 0;
  bool scheduled = false;

  @override
  Future<bool> requestPermission() async => false;

  @override
  Future<void> scheduleHungerPauseEnd({
    required DateTime when,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    scheduled = true;
  }

  @override
  Future<void> cancelHungerPauseEnd() async {
    cancels++;
  }
}

class _GatedPermissionService extends NotificationService {
  final answer = Completer<bool>();
  bool scheduled = false;
  int cancels = 0;

  @override
  Future<bool> requestPermission() => answer.future;

  @override
  Future<void> scheduleHungerPauseEnd({
    required DateTime when,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    scheduled = true;
  }

  @override
  Future<void> cancelHungerPauseEnd() async {
    cancels++;
  }
}

void main() {
  final ru = lookupS(const Locale('ru'));

  group('hunger pause outside the screen', () {
    testWidgets('keeps counting down after the screen is left and reopened', (
      tester,
    ) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      final platform = _installPlatform();
      _registerNotifications(NotificationService());
      var now = _baseNow();
      final end = now.add(const Duration(seconds: pauseSeconds));

      await tester.pumpWidget(lazyApp(home: HungerCheckInPage(now: () => now)));
      await tester.pump();
      await _startPause(tester, 'Пауза 10 минут');
      await _settleDiskIo(tester);

      expect(find.text('10:00'), findsOneWidget);
      expect(platform.pending.keys, [_pauseNotificationId]);
      expect(
        platform.pending[_pauseNotificationId]?['title'],
        ru.lazyHungerPauseNotificationTitle,
      );

      // Уходим с экрана: таймер снят, но запись и уведомление остаются.
      await tester.pumpWidget(lazyApp(home: const Scaffold(body: Text('x'))));
      await _settleDiskIo(tester);
      final saved = _settings(docs)['hungerPause'] as Map<String, dynamic>?;
      expect(saved?['until'], end.millisecondsSinceEpoch);
      expect(platform.pending.keys, [_pauseNotificationId]);

      // Прошло три минуты — возвращаемся на экран.
      now = now.add(const Duration(minutes: 3));
      await tester.pumpWidget(lazyApp(home: HungerCheckInPage(now: () => now)));
      await _settleDiskIo(tester);
      expect(find.text('7:00'), findsOneWidget);
      expect(find.text('Пауза 10 минут'), findsNothing);

      now = now.add(const Duration(seconds: 1));
      await tester.pump(const Duration(seconds: 1));
      expect(find.text('6:59'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('shows the result once after an expired pause and forgets it', (
      tester,
    ) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      final now = _baseNow();
      _writeSettings(docs, {
        'hungerPause': {
          'until': now
              .subtract(const Duration(minutes: 1))
              .millisecondsSinceEpoch,
        },
      });

      await tester.pumpWidget(lazyApp(home: HungerCheckInPage(now: () => now)));
      await _settleDiskIo(tester);

      expect(find.textContaining('Пауза закончилась'), findsOneWidget);
      expect(find.text('Остановить'), findsNothing);
      expect(_settings(docs).containsKey('hungerPause'), isFalse);
    });

    testWidgets('stopping a pause forgets it and cancels the reminder', (
      tester,
    ) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      final platform = _installPlatform();
      _registerNotifications(NotificationService());
      final now = _baseNow();

      await tester.pumpWidget(lazyApp(home: HungerCheckInPage(now: () => now)));
      await tester.pump();
      await _startPause(tester, 'Пауза 10 минут');
      await _settleDiskIo(tester);
      expect(platform.pending.keys, [_pauseNotificationId]);
      expect(_settings(docs).containsKey('hungerPause'), isTrue);

      await tester.tap(find.text('Остановить'));
      await tester.pump();
      await _settleDiskIo(tester);

      expect(find.text('Пауза 10 минут'), findsOneWidget);
      expect(platform.pending, isEmpty);
      expect(_settings(docs).containsKey('hungerPause'), isFalse);
    });

    testWidgets('drops a stored pause that is too far in the future', (
      tester,
    ) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      final now = _baseNow();
      _writeSettings(docs, {
        'hungerPause': {
          'until': now.add(const Duration(hours: 2)).millisecondsSinceEpoch,
        },
      });

      await tester.pumpWidget(lazyApp(home: HungerCheckInPage(now: () => now)));
      await _settleDiskIo(tester);

      expect(find.text('Остановить'), findsNothing);
      expect(find.textContaining('Пауза закончилась'), findsNothing);
      expect(_settings(docs).containsKey('hungerPause'), isFalse);
    });

    testWidgets('drops a malformed stored pause', (tester) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      _writeSettings(docs, {
        'hungerPause': {'until': 'soon'},
      });

      await tester.pumpWidget(lazyApp(home: const HungerCheckInPage()));
      await _settleDiskIo(tester);

      expect(find.text('Остановить'), findsNothing);
      expect(find.textContaining('Пауза закончилась'), findsNothing);
      expect(_settings(docs).containsKey('hungerPause'), isFalse);
    });

    testWidgets('still runs without notification permission and says so', (
      tester,
    ) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      final service = _NoPermissionService();
      _registerNotifications(service);
      final now = _baseNow();

      await tester.pumpWidget(lazyApp(home: HungerCheckInPage(now: () => now)));
      await tester.pump();
      await _startPause(tester, 'Пауза 10 минут');
      await _settleDiskIo(tester);

      expect(find.text('10:00'), findsOneWidget);
      expect(service.scheduled, isFalse);
      expect(find.text(ru.lazyMeasurementsNotificationsDenied), findsOneWidget);
      expect(_settings(docs).containsKey('hungerPause'), isTrue);

      await tester.tap(find.text('Остановить'));
      await tester.pump();
      await _settleDiskIo(tester);
      expect(service.cancels, 1);
      expect(find.text('Пауза 10 минут'), findsOneWidget);

      await tester.pumpWidget(const SizedBox());
      await tester.pump(const Duration(seconds: 5));
      expect(tester.takeException(), isNull);
    });

    testWidgets('stopping while the permission prompt is open leaves no ping', (
      tester,
    ) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      final service = _GatedPermissionService();
      _registerNotifications(service);
      final now = _baseNow();

      await tester.pumpWidget(lazyApp(home: HungerCheckInPage(now: () => now)));
      await tester.pump();
      await _startPause(tester, 'Пауза 10 минут');
      expect(find.text('10:00'), findsOneWidget);

      // «Остановить», пока системный диалог разрешения ещё не ответил.
      await tester.tap(find.text('Остановить'));
      await tester.pump();
      service.answer.complete(true);
      await tester.pump();
      await tester.pump();

      expect(service.scheduled, isFalse);
      expect(service.cancels, greaterThanOrEqualTo(1));
      expect(find.text('Пауза 10 минут'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });

    testWidgets('the reminder speaks the app language', (tester) async {
      final docs = _tempDocs();
      _serveDocuments(docs);
      final platform = _installPlatform();
      _registerNotifications(NotificationService());
      final now = _baseNow();
      final en = lookupS(const Locale('en'));

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: HungerCheckInPage(now: () => now),
        ),
      );
      await tester.pump();
      await _startPause(tester, 'Pause for 10 minutes');
      await _settleDiskIo(tester);

      final pending = platform.pending[_pauseNotificationId]!;
      expect(pending['title'], en.lazyHungerPauseNotificationTitle);
      expect(pending['body'], en.lazyHungerPauseNotificationBody);
      final specifics = pending['platformSpecifics'] as Map;
      expect(specifics['channelName'], en.lazyHungerPauseChannelName);
      expect(
        specifics['channelDescription'],
        en.lazyHungerPauseChannelDescription,
      );

      for (final text in [
        en.lazyHungerPauseNotificationTitle,
        en.lazyHungerPauseNotificationBody,
        en.lazyHungerPauseChannelName,
        en.lazyHungerPauseChannelDescription,
      ]) {
        expect(text, isNotEmpty);
        expect(_hasCyrillic(text), isFalse, reason: text);
      }
      for (final text in [
        ru.lazyHungerPauseNotificationTitle,
        ru.lazyHungerPauseNotificationBody,
        ru.lazyHungerPauseChannelName,
        ru.lazyHungerPauseChannelDescription,
      ]) {
        expect(_hasCyrillic(text), isTrue, reason: text);
      }
      expect(
        ru.lazyHungerPauseNotificationTitle,
        isNot(en.lazyHungerPauseNotificationTitle),
      );
      expect(
        ru.lazyHungerPauseNotificationBody,
        isNot(en.lazyHungerPauseNotificationBody),
      );

      await tester.pumpWidget(const SizedBox());
      expect(tester.takeException(), isNull);
    });
  });
}
