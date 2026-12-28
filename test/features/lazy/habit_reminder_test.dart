import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter/services.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/domain/entity/app_theme_entity.dart';
import 'package:opennutritracker/core/domain/entity/config_entity.dart';
import 'package:opennutritracker/core/domain/entity/intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_gender_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_pal_entity.dart';
import 'package:opennutritracker/core/domain/entity/user_weight_goal_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/lazy/habit_reminder.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';
import 'package:opennutritracker/features/lazy/weekly_habit.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../helpers/fake_notification_platform.dart';
import 'l10n_harness.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');
const _habitNotificationId = 92;
const _reminderSwitch = 'lazy-habit-reminder-switch';
const _reminderTime = 'lazy-habit-reminder-time';

Directory _tempDocs() {
  final docs = Directory.systemTemp.createTempSync('habit_reminder_test');
  addTearDown(() {
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });
  return docs;
}

/// Points path_provider at [docs] so the tab's settings and check-ins land in
/// a throwaway folder.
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

/// Saving and reading go through the real disk, so real time and frames are
/// alternated: a single `runAsync` is not enough.
Future<void> _settleDiskIo(WidgetTester tester, {int cycles = 30}) async {
  for (var i = 0; i < cycles; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
}

void _registerNotifications(NotificationService service) {
  locator.registerSingleton<NotificationService>(service);
  addTearDown(locator.reset);
}

/// Installs the fake notification platform from inside the test body: widget
/// tests verify that `debugDefaultTargetPlatformOverride` is restored before
/// the group's tear-downs run.
void _installPlatform(FakeNotificationPlatform platform) {
  platform.install();
  addTearDown(platform.uninstall);
}

double _contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  return la > lb ? (la + 0.05) / (lb + 0.05) : (lb + 0.05) / (la + 0.05);
}

/// The colour a [Text] actually paints with, after theme and inherited
/// defaults have been resolved into the paragraph style.
Color? _paragraphColor(WidgetTester tester, String text) =>
    tester.renderObject<RenderParagraph>(find.text(text)).text.style?.color;

Widget _use24HourClock(BuildContext context, Widget? child) => MediaQuery(
  data: MediaQuery.of(context).copyWith(alwaysUse24HourFormat: true),
  child: child!,
);

Widget _habitCard({
  HabitReminder reminder = const HabitReminder(),
  bool busy = false,
  ValueChanged<bool>? onToggle,
  VoidCallback? onPickTime,
}) => Scaffold(
  body: SingleChildScrollView(
    child: HabitCard(
      state: const HabitState(habitId: 'walk'),
      now: DateTime(2026, 12, 23),
      onToggleToday: () {},
      onPick: (_) {},
      reminder: reminder,
      reminderBusy: busy,
      onToggleReminder: onToggle,
      onPickReminderTime: onPickTime,
    ),
  ),
);

bool _reminderSwitchValue(WidgetTester tester) => tester
    .widget<SwitchListTile>(
      find.descendant(
        of: find.bySemanticsIdentifier(_reminderSwitch),
        matching: find.byType(SwitchListTile),
      ),
    )
    .value;

Future<void> _scheduleAt(
  NotificationService service,
  int hour,
  int minute,
  S s,
) => service.scheduleHabitReminder(
  hour: hour,
  minute: minute,
  title: s.lazyHabitReminderNotificationTitle,
  body: s.lazyHabitReminderNotificationBody,
  channelName: s.lazyHabitReminderChannelName,
  channelDescription: s.lazyHabitReminderChannelDescription,
);

Future<void> _pumpLazyPage(
  WidgetTester tester, {
  Locale locale = const Locale('en'),
  TransitionBuilder? builder,
}) async {
  tester.view.physicalSize = const Size(411, 3000);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    lazyApp(
      locale: locale,
      builder: builder,
      home: const Scaffold(body: LazyPage()),
    ),
  );
  await _settleDiskIo(tester);
}

DateTime _scheduledAt(FakeNotificationPlatform platform, int id) =>
    DateTime.parse(platform.pending[id]!['scheduledDateTime']! as String);

/// Picks [hour]:[minute] in the time picker's keyboard entry mode.
Future<void> _enterTime(
  WidgetTester tester, {
  required String hour,
  required String minute,
}) async {
  await tester.tap(find.bySemanticsIdentifier(_reminderTime));
  await tester.pumpAndSettle();
  await tester.tap(find.byIcon(Icons.keyboard_outlined));
  await tester.pumpAndSettle();
  await tester.enterText(find.byType(TextField).first, hour);
  await tester.enterText(find.byType(TextField).last, minute);
  await tester.tap(find.text('OK'));
  await tester.pumpAndSettle();
  await _settleDiskIo(tester);
}

class _FakeUser implements GetUserUsecase {
  @override
  Future<UserEntity> getUserData() async => UserEntity(
    birthday: DateTime(1990, 1, 1),
    heightCM: 170,
    weightKG: 90,
    gender: UserGenderEntity.male,
    goal: UserWeightGoalEntity.loseWeight,
    pal: UserPALEntity.sedentary,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeConfig implements GetConfigUsecase {
  @override
  Future<ConfigEntity> getConfig() async => ConfigEntity(
    true,
    true,
    false,
    AppThemeEntity.system,
    dayStartOffsetHours: 4,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWeightLog implements GetWeightLogUsecase {
  @override
  Future<List<WeightLogEntity>> getAllEntries() async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _EmptyIntake implements GetIntakeUsecase {
  @override
  Future<List<IntakeEntity>> getBreakfastIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  Future<List<IntakeEntity>> getLunchIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  Future<List<IntakeEntity>> getDinnerIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  Future<List<IntakeEntity>> getSnackIntakeByDay(
    DateTime day, {
    int dayStartOffsetHours = 0,
    int dayStartOffsetMinutes = 0,
  }) async => const [];

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _DeniedNotifications extends NotificationService {
  int schedules = 0;
  int requests = 0;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return false;
  }

  @override
  Future<void> scheduleHabitReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    schedules++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('HabitReminder', () {
    test('defaults to a quiet 19:00 reminder', () {
      const r = HabitReminder();
      expect(r.enabled, isFalse);
      expect(r.hour, HabitReminder.defaultHour);
      expect(r.minute, 0);
      expect(r.timeLabel, '19:00');
    });

    test('falls back to defaults for missing, wrong and broken values', () {
      expect(HabitReminder.fromJson(null), const HabitReminder());
      expect(HabitReminder.fromJson('on'), const HabitReminder());
      expect(HabitReminder.fromJson([1, 2]), const HabitReminder());
      expect(HabitReminder.fromJson({}), const HabitReminder());
      expect(
        HabitReminder.fromJson({'on': 'yes', 'h': '8', 'm': 5.5}),
        const HabitReminder(),
      );
      expect(
        HabitReminder.fromJson({'on': true, 'h': 24, 'm': 60}),
        const HabitReminder(enabled: true),
      );
      expect(
        HabitReminder.fromJson({'on': true, 'h': -1, 'm': -1}),
        const HabitReminder(enabled: true),
      );
    });

    test('reads and writes the stored shape', () {
      final r = HabitReminder.fromJson({'on': true, 'h': 8, 'm': 5});
      expect(r.enabled, isTrue);
      expect(r.hour, 8);
      expect(r.minute, 5);
      expect(r.toJson(), {'on': true, 'h': 8, 'm': 5});
    });

    test('pads the minute in the time label', () {
      expect(const HabitReminder(hour: 8, minute: 5).timeLabel, '8:05');
      expect(const HabitReminder(hour: 0, minute: 0).timeLabel, '0:00');
      expect(const HabitReminder(hour: 23, minute: 59).timeLabel, '23:59');
    });

    test('copyWith changes only what was asked and equality is by value', () {
      const base = HabitReminder(enabled: true, hour: 8, minute: 30);
      expect(base.copyWith(), base);
      expect(
        base.copyWith(enabled: false),
        const HabitReminder(hour: 8, minute: 30),
      );
      expect(
        base.copyWith(minute: 45),
        const HabitReminder(enabled: true, hour: 8, minute: 45),
      );
      expect(
        base.copyWith(hour: 9).hashCode,
        const HabitReminder(enabled: true, hour: 9, minute: 30).hashCode,
      );
      expect(base, const HabitReminder(enabled: true, hour: 8, minute: 30));
      expect(
        base,
        isNot(const HabitReminder(enabled: true, hour: 8, minute: 31)),
      );
    });
  });

  group('HabitCard reminder block', () {
    testWidgets('stays out of the card when the page cannot handle it', (
      tester,
    ) async {
      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: _habitCard()),
      );

      expect(find.bySemanticsIdentifier(_reminderSwitch), findsNothing);
      expect(find.text('Remind me about this habit'), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
    });

    testWidgets('shows the quiet off state and asks to switch on', (
      tester,
    ) async {
      final toggled = <bool>[];
      var picked = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _habitCard(onToggle: toggled.add, onPickTime: () => picked++),
        ),
      );

      expect(find.text('Remind me about this habit'), findsOneWidget);
      expect(find.text('Quiet evening notification'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);
      expect(find.text('Time'), findsNothing);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      expect(toggled, [true]);
      expect(picked, 0);
    });

    testWidgets('shows the daily summary and the time row when on', (
      tester,
    ) async {
      final toggled = <bool>[];
      var picked = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _habitCard(
            reminder: const HabitReminder(enabled: true, hour: 20, minute: 30),
            onToggle: toggled.add,
            onPickTime: () => picked++,
          ),
        ),
      );

      expect(find.text('Remind me about this habit'), findsOneWidget);
      expect(find.text('Every day at 20:30'), findsOneWidget);
      expect(find.text('Quiet evening notification'), findsNothing);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('20:30'), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await tester.tap(find.bySemanticsIdentifier(_reminderTime));
      expect(toggled, [false]);
      expect(picked, 1);
    });

    testWidgets('speaks Russian in both states', (tester) async {
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: _habitCard(onToggle: (_) {}, onPickTime: () {}),
        ),
      );
      expect(find.text('Напоминать о привычке'), findsOneWidget);
      expect(find.text('Тихое уведомление вечером'), findsOneWidget);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: _habitCard(
            reminder: const HabitReminder(enabled: true, hour: 20, minute: 30),
            onToggle: (_) {},
            onPickTime: () {},
          ),
        ),
      );
      expect(find.text('Каждый день в 20:30'), findsOneWidget);
      expect(find.text('Время'), findsOneWidget);
      expect(find.text('20:30'), findsOneWidget);
    });

    testWidgets('ignores taps while the setting is being saved', (
      tester,
    ) async {
      var toggled = 0;
      var picked = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _habitCard(
            reminder: const HabitReminder(enabled: true, hour: 20, minute: 30),
            busy: true,
            onToggle: (_) => toggled++,
            onPickTime: () => picked++,
          ),
        ),
      );

      expect(
        tester.widget<SwitchListTile>(find.byType(SwitchListTile)).onChanged,
        isNull,
      );
      final timeRow = tester.widget<ListTile>(
        find.descendant(
          of: find.bySemanticsIdentifier(_reminderTime),
          matching: find.byType(ListTile),
        ),
      );
      expect(timeRow.onTap, isNull);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await tester.tap(find.bySemanticsIdentifier(_reminderTime));
      expect(toggled, 0);
      expect(picked, 0);
    });

    testWidgets('keeps both reminder rows at least 48dp tall', (tester) async {
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _habitCard(
            reminder: const HabitReminder(enabled: true, hour: 20, minute: 30),
            onToggle: (_) {},
            onPickTime: () {},
          ),
        ),
      );

      for (final id in [_reminderSwitch, _reminderTime]) {
        final size = tester.getSize(find.bySemanticsIdentifier(id));
        expect(size.height, greaterThanOrEqualTo(48));
        expect(size.width, greaterThanOrEqualTo(48));
      }
    });

    testWidgets('fits a small screen at 200% text in both languages', (
      tester,
    ) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);

      for (final locale in const [Locale('en'), Locale('ru')]) {
        await tester.pumpWidget(
          lazyApp(
            locale: locale,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(
                context,
              ).copyWith(textScaler: const TextScaler.linear(2)),
              child: child!,
            ),
            home: _habitCard(
              reminder: const HabitReminder(
                enabled: true,
                hour: 20,
                minute: 30,
              ),
              onToggle: (_) {},
              onPickTime: () {},
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        expect(find.bySemanticsIdentifier(_reminderSwitch), findsOneWidget);
        expect(find.bySemanticsIdentifier(_reminderTime), findsOneWidget);
      }
    });

    testWidgets('keeps the reminder rows at WCAG AA in both themes', (
      tester,
    ) async {
      for (final palette in [AppPalette.light, AppPalette.dark]) {
        await tester.pumpWidget(
          lazyApp(
            locale: const Locale('en'),
            theme: buildAppTheme(palette),
            home: _habitCard(
              reminder: const HabitReminder(
                enabled: true,
                hour: 20,
                minute: 30,
              ),
              onToggle: (_) {},
              onPickTime: () {},
            ),
          ),
        );
        // MaterialApp cross-fades theme changes, so let the new theme land.
        await tester.pumpAndSettle();

        final title = _paragraphColor(tester, 'Remind me about this habit');
        expect(title, palette.textStrong);
        expect(_contrast(title!, palette.surface), greaterThanOrEqualTo(4.5));

        final subtitle = _paragraphColor(tester, 'Every day at 20:30');
        expect(subtitle, palette.textMuted);
        expect(
          _contrast(subtitle!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );

        final timeTitle = _paragraphColor(tester, 'Time');
        expect(timeTitle, palette.textStrong);
        expect(
          _contrast(timeTitle!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );

        final timeValue = tester.widget<Text>(find.text('20:30'));
        expect(timeValue.style?.color, palette.textStrong);
        expect(
          _contrast(timeValue.style!.color!, palette.surface),
          greaterThanOrEqualTo(4.5),
        );

        for (final icon in [Icons.alarm, Icons.schedule]) {
          final color = IconTheme.of(tester.element(find.byIcon(icon))).color;
          expect(color, palette.textMuted);
          expect(_contrast(color!, palette.surface), greaterThanOrEqualTo(3.0));
        }
      }
    });
  });

  group('NotificationService habit reminder', () {
    late FakeNotificationPlatform platform;

    setUp(() {
      platform = FakeNotificationPlatform()..install();
      addTearDown(platform.uninstall);
    });

    final en = lookupS(const Locale('en'));

    test('schedules a quiet daily reminder at the chosen local time', () async {
      await _scheduleAt(NotificationService(), 20, 30, en);

      expect(platform.pending.keys, [_habitNotificationId]);
      final pending = platform.pending[_habitNotificationId]!;
      expect(pending['title'], en.lazyHabitReminderNotificationTitle);
      expect(pending['body'], en.lazyHabitReminderNotificationBody);
      // Daily repeat at the same wall-clock time.
      expect(pending['matchDateTimeComponents'], DateTimeComponents.time.index);
      final scheduled = _scheduledAt(platform, _habitNotificationId);
      expect(scheduled.hour, 20);
      expect(scheduled.minute, 30);

      final specifics = pending['platformSpecifics'] as Map;
      expect(specifics['channelId'], 'habit_reminder');
      expect(specifics['channelName'], en.lazyHabitReminderChannelName);
      expect(
        specifics['channelDescription'],
        en.lazyHabitReminderChannelDescription,
      );
      // Quiet: low importance and low priority, no heads-up popup.
      expect(specifics['importance'], Importance.low.value);
      expect(specifics['priority'], Priority.low.value);
    });

    test('a second time replaces the pending reminder in place', () async {
      final service = NotificationService();
      await _scheduleAt(service, 19, 0, en);
      final first = _scheduledAt(platform, _habitNotificationId);

      await _scheduleAt(service, 8, 30, en);

      expect(platform.pending.keys, [_habitNotificationId]);
      final second = _scheduledAt(platform, _habitNotificationId);
      expect(second, isNot(first));
      expect(second.hour, 8);
      expect(second.minute, 30);
    });

    test('cancelling removes only the habit reminder', () async {
      final service = NotificationService();
      await _scheduleAt(service, 19, 0, en);
      platform.pending[7] = {'id': 7};

      await service.cancelHabitReminder();

      expect(platform.pending.keys, [7]);
    });

    test('cancelAllScheduled takes the habit reminder down too', () async {
      final service = NotificationService();
      await _scheduleAt(service, 19, 0, en);

      await service.cancelAllScheduled();

      expect(platform.pending, isEmpty);
    });
  });

  group('LazyPage habit reminder', () {
    late Directory docs;
    late FakeNotificationPlatform platform;

    setUp(() {
      docs = _tempDocs();
      _serveDocuments(docs);
      platform = FakeNotificationPlatform();
      locator.registerSingleton<GetUserUsecase>(_FakeUser());
      locator.registerSingleton<GetConfigUsecase>(_FakeConfig());
      locator.registerSingleton<GetWeightLogUsecase>(_FakeWeightLog());
      locator.registerSingleton<GetIntakeUsecase>(_EmptyIntake());
    });

    tearDown(() async {
      await locator.reset();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    testWidgets('switching on schedules the daily reminder and saves it', (
      tester,
    ) async {
      _installPlatform(platform);
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
      });
      _registerNotifications(NotificationService());
      await _pumpLazyPage(tester);

      expect(find.text('Quiet evening notification'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(platform.pending.keys, [_habitNotificationId]);
      final pending = platform.pending[_habitNotificationId]!;
      expect(pending['title'], 'Habit of the week');
      expect(
        pending['body'],
        'One small step for this week. Mark it if it worked out.',
      );
      expect(pending['matchDateTimeComponents'], DateTimeComponents.time.index);
      final scheduled = _scheduledAt(platform, _habitNotificationId);
      expect(scheduled.hour, 19);
      expect(scheduled.minute, 0);
      final specifics = pending['platformSpecifics'] as Map;
      expect(specifics['channelId'], 'habit_reminder');
      expect(specifics['channelName'], 'Habit reminder');
      expect(
        specifics['channelDescription'],
        'Daily reminder to mark the habit of the week',
      );
      expect(specifics['importance'], Importance.low.value);
      expect(specifics['priority'], Priority.low.value);

      expect(find.text('Every day at 19:00'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('19:00'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(_settings(docs)['habitReminder'], {'on': true, 'h': 19, 'm': 0});
      expect(tester.takeException(), isNull);
    });

    testWidgets('switching off cancels the notification and remembers it', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 20, 'm': 30},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleAt(service, 20, 30, en));
      platform.pending[7] = {'id': 7};
      await _pumpLazyPage(tester);

      expect(find.text('Every day at 20:30'), findsOneWidget);
      expect(find.text('20:30'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(platform.pending.keys, [7]);
      expect(find.text('Quiet evening notification'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(_settings(docs)['habitReminder'], {'on': false, 'h': 20, 'm': 30});
    });

    testWidgets('denied permission leaves the switch off and says why', (
      tester,
    ) async {
      _installPlatform(platform);
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
      });
      final service = _DeniedNotifications();
      _registerNotifications(service);
      await _pumpLazyPage(tester);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(service.schedules, 0);
      expect(platform.pending, isEmpty);
      expect(
        find.text(
          'Notifications are blocked. Allow them in your phone settings.',
        ),
        findsOneWidget,
      );
      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.text('Quiet evening notification'), findsOneWidget);
      expect(_settings(docs)['habitReminder'], {'on': false, 'h': 19, 'm': 0});
    });

    testWidgets('a failed schedule keeps the switch off and offers a retry', (
      tester,
    ) async {
      _installPlatform(platform);
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
      });
      _registerNotifications(NotificationService());
      platform.failNextSchedule = true;
      await _pumpLazyPage(tester);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(find.text('Could not set up the reminder.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(platform.pending, isEmpty);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.text('Quiet evening notification'), findsOneWidget);
      // Nothing was saved, so the switch never claims a reminder that the
      // phone does not have.
      expect(_settings(docs).containsKey('habitReminder'), isFalse);

      // Let the snackbar slide in before reaching for its action.
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try again'));
      await _settleDiskIo(tester);

      expect(platform.pending.keys, [_habitNotificationId]);
      expect(_scheduledAt(platform, _habitNotificationId).hour, 19);
      expect(find.text('Every day at 19:00'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(_settings(docs)['habitReminder'], {'on': true, 'h': 19, 'm': 0});
    });

    testWidgets('a new time picked in the dialog moves the notification', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 19, 'm': 0},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleAt(service, 19, 0, en));
      await _pumpLazyPage(tester, builder: _use24HourClock);

      expect(find.text('Every day at 19:00'), findsOneWidget);

      await _enterTime(tester, hour: '8', minute: '30');

      final scheduled = _scheduledAt(platform, _habitNotificationId);
      expect(scheduled.hour, 8);
      expect(scheduled.minute, 30);
      expect(_settings(docs)['habitReminder'], {'on': true, 'h': 8, 'm': 30});
      expect(find.text('Every day at 8:30'), findsOneWidget);
      expect(find.text('8:30'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed reschedule keeps the old time, retry applies it', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 19, 'm': 0},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleAt(service, 19, 0, en));
      await _pumpLazyPage(tester, builder: _use24HourClock);
      platform.failNextSchedule = true;

      await _enterTime(tester, hour: '8', minute: '30');

      expect(find.text('Could not set up the reminder.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      // The old reminder is still what the phone has, so both the switch and
      // the stored time keep showing 19:00.
      expect(find.text('Every day at 19:00'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(_settings(docs)['habitReminder'], {'on': true, 'h': 19, 'm': 0});
      expect(_scheduledAt(platform, _habitNotificationId).hour, 19);

      await tester.pumpAndSettle();
      await tester.tap(find.text('Try again'));
      await _settleDiskIo(tester);

      final moved = _scheduledAt(platform, _habitNotificationId);
      expect(moved.hour, 8);
      expect(moved.minute, 30);
      expect(_settings(docs)['habitReminder'], {'on': true, 'h': 8, 'm': 30});
      expect(find.text('Every day at 8:30'), findsOneWidget);
    });

    testWidgets('a non-map stored reminder falls back to the quiet off state', (
      tester,
    ) async {
      _installPlatform(platform);
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': 'evening',
      });
      _registerNotifications(NotificationService());
      await _pumpLazyPage(tester);

      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.text('Quiet evening notification'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('out-of-range stored times fall back to 19:00', (tester) async {
      _installPlatform(platform);
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 24, 'm': 75},
      });
      _registerNotifications(NotificationService());
      await _pumpLazyPage(tester);

      expect(_reminderSwitchValue(tester), isTrue);
      expect(find.text('Every day at 19:00'), findsOneWidget);
      expect(find.text('19:00'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('cancelling the time dialog leaves the reminder as it was', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 19, 'm': 0},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleAt(service, 19, 0, en));
      await _pumpLazyPage(tester, builder: _use24HourClock);
      final before = _scheduledAt(platform, _habitNotificationId);

      await tester.tap(find.bySemanticsIdentifier(_reminderTime));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Cancel'));
      await tester.pumpAndSettle();
      await _settleDiskIo(tester);

      expect(find.byType(Dialog), findsNothing);
      expect(_scheduledAt(platform, _habitNotificationId), before);
      expect(platform.pending.keys, [_habitNotificationId]);
      expect(_settings(docs)['habitReminder'], {'on': true, 'h': 19, 'm': 0});
      expect(find.text('Every day at 19:00'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a failed cancel keeps the switch on and the retry turns it '
        'off', (tester) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 20, 'm': 30},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleAt(service, 20, 30, en));
      platform.pending[7] = {'id': 7};
      await _pumpLazyPage(tester);
      platform.failNextCancel = true;

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(find.text('Could not set up the reminder.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      // The phone still has the reminder, so the switch keeps showing it on.
      expect(_reminderSwitchValue(tester), isTrue);
      expect(find.text('Every day at 20:30'), findsOneWidget);
      expect(
        platform.pending.keys,
        containsAll(<int>[_habitNotificationId, 7]),
      );
      expect(_settings(docs)['habitReminder'], {'on': true, 'h': 20, 'm': 30});

      await tester.pumpAndSettle();
      await tester.tap(find.text('Try again'));
      await _settleDiskIo(tester);

      expect(platform.pending.keys, [7]);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.text('Quiet evening notification'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);
      expect(_settings(docs)['habitReminder'], {'on': false, 'h': 20, 'm': 30});
    });

    testWidgets('marking the habit today keeps the reminder setting intact', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 20, 'm': 30},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleAt(service, 20, 30, en));
      await _pumpLazyPage(tester);
      final now = DateTime.now();

      await tester.tap(find.text('Mark today'));
      await _settleDiskIo(tester);

      expect(find.text('Done today'), findsOneWidget);
      final saved = _settings(docs);
      // The habit write rewrites the whole `habit` value; the reminder lives
      // under its own key and must survive it.
      expect((saved['habit'] as Map)['done'], contains(dayKey(now)));
      expect(saved['habitReminder'], {'on': true, 'h': 20, 'm': 30});
      expect(platform.pending.keys, [_habitNotificationId]);
      expect(_reminderSwitchValue(tester), isTrue);
    });

    testWidgets('turning the reminder off never asks for permission', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'habit': {'id': 'walk'},
        'habitReminder': {'on': true, 'h': 20, 'm': 30},
      });
      final service = _DeniedNotifications();
      _registerNotifications(service);
      await tester.runAsync(
        () => _scheduleAt(NotificationService(), 20, 30, en),
      );
      await _pumpLazyPage(tester);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(service.requests, 0);
      expect(platform.pending, isEmpty);
      expect(find.text('Quiet evening notification'), findsOneWidget);
      expect(
        find.text(
          'Notifications are blocked. Allow them in your phone settings.',
        ),
        findsNothing,
      );
      expect(_reminderSwitchValue(tester), isFalse);
      expect(_settings(docs)['habitReminder'], {'on': false, 'h': 20, 'm': 30});
    });
  });
}
