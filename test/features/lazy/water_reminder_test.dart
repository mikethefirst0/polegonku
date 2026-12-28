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
import 'package:opennutritracker/core/domain/entity/water_intake_entity.dart';
import 'package:opennutritracker/core/domain/entity/weight_log_entity.dart';
import 'package:opennutritracker/core/domain/usecase/get_config_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_user_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_water_intake_usecase.dart';
import 'package:opennutritracker/core/domain/usecase/get_weight_log_usecase.dart';
import 'package:opennutritracker/core/styles/app_palette.dart';
import 'package:opennutritracker/core/styles/app_theme.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/core/utils/locator.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/features/lazy/lazy_page.dart';
import 'package:opennutritracker/features/lazy/water_card.dart';
import 'package:opennutritracker/features/lazy/water_reminder.dart';
import 'package:opennutritracker/generated/l10n.dart';

import '../../helpers/fake_notification_platform.dart';
import 'l10n_harness.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');
const _waterNotificationId = 93;
const _habitNotificationId = 92;
const _reminderSwitch = 'lazy-water-reminder-switch';
const _reminderTime = 'lazy-water-reminder-time';

Directory _tempDocs() {
  final docs = Directory.systemTemp.createTempSync('water_reminder_test');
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

Widget _waterCard({
  WaterReminder reminder = const WaterReminder(),
  bool busy = false,
  ValueChanged<bool>? onToggle,
  VoidCallback? onPickTime,
  VoidCallback? onAdd,
}) => Scaffold(
  body: SingleChildScrollView(
    child: WaterCard(
      drunkMl: 1000,
      goalMl: 2000,
      onAdd: onAdd ?? () {},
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

Future<void> _scheduleWaterAt(
  NotificationService service,
  int hour,
  int minute,
  S s,
) => service.scheduleWaterReminder(
  hour: hour,
  minute: minute,
  title: s.lazyWaterReminderNotificationTitle,
  body: s.lazyWaterReminderNotificationBody,
  channelName: s.lazyWaterReminderChannelName,
  channelDescription: s.lazyWaterReminderChannelDescription,
);

Future<void> _scheduleHabitAt(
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
    dailyWaterGoalMl: 2000,
  );

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakeWater implements GetWaterIntakeUsecase {
  final entries = [
    WaterIntakeEntity(id: 'w0', dateTime: DateTime.now(), amountMl: 1000),
  ];

  @override
  Future<List<WaterIntakeEntity>> getTodayEntries({
    required int dayStartOffsetTotalMinutes,
  }) async => List<WaterIntakeEntity>.of(entries);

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
  int cancels = 0;

  @override
  Future<bool> requestPermission() async {
    requests++;
    return false;
  }

  @override
  Future<void> scheduleWaterReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    schedules++;
  }

  @override
  Future<void> cancelWaterReminder() async {
    cancels++;
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  group('WaterReminder', () {
    test('defaults to a quiet midday reminder', () {
      const r = WaterReminder();
      expect(r.enabled, isFalse);
      expect(r.hour, WaterReminder.defaultHour);
      expect(r.minute, 0);
      expect(r.timeLabel, '12:00');
    });

    test('falls back to defaults for missing, wrong and broken values', () {
      expect(WaterReminder.fromJson(null), const WaterReminder());
      expect(WaterReminder.fromJson('on'), const WaterReminder());
      expect(WaterReminder.fromJson([1, 2]), const WaterReminder());
      expect(WaterReminder.fromJson({}), const WaterReminder());
      expect(
        WaterReminder.fromJson({'on': 'yes', 'h': '8', 'm': 5.5}),
        const WaterReminder(),
      );
      expect(
        WaterReminder.fromJson({'on': true, 'h': 24, 'm': 60}),
        const WaterReminder(enabled: true),
      );
      expect(
        WaterReminder.fromJson({'on': true, 'h': -1, 'm': -1}),
        const WaterReminder(enabled: true),
      );
    });

    test('reads and writes the stored shape', () {
      final r = WaterReminder.fromJson({'on': true, 'h': 8, 'm': 5});
      expect(r.enabled, isTrue);
      expect(r.hour, 8);
      expect(r.minute, 5);
      expect(r.toJson(), {'on': true, 'h': 8, 'm': 5});
    });

    test('pads the minute in the time label', () {
      expect(const WaterReminder(hour: 8, minute: 5).timeLabel, '8:05');
      expect(const WaterReminder(hour: 0, minute: 0).timeLabel, '0:00');
      expect(const WaterReminder(hour: 23, minute: 59).timeLabel, '23:59');
    });

    test('copyWith changes only what was asked and equality is by value', () {
      const base = WaterReminder(enabled: true, hour: 8, minute: 30);
      expect(base.copyWith(), base);
      expect(
        base.copyWith(enabled: false),
        const WaterReminder(hour: 8, minute: 30),
      );
      expect(
        base.copyWith(minute: 45),
        const WaterReminder(enabled: true, hour: 8, minute: 45),
      );
      expect(
        base.copyWith(hour: 9).hashCode,
        const WaterReminder(enabled: true, hour: 9, minute: 30).hashCode,
      );
      expect(base, const WaterReminder(enabled: true, hour: 8, minute: 30));
      expect(
        base,
        isNot(const WaterReminder(enabled: true, hour: 8, minute: 31)),
      );
    });
  });

  group('WaterCard reminder block', () {
    testWidgets('stays out of the card when the page cannot handle it', (
      tester,
    ) async {
      await tester.pumpWidget(
        lazyApp(locale: const Locale('en'), home: _waterCard()),
      );

      expect(find.bySemanticsIdentifier(_reminderSwitch), findsNothing);
      expect(find.text('Remind me to drink water'), findsNothing);
      expect(find.byType(SwitchListTile), findsNothing);
    });

    testWidgets('shows the quiet off state and asks to switch on', (
      tester,
    ) async {
      final toggled = <bool>[];
      final added = <int>[];
      var picked = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _waterCard(
            onAdd: () => added.add(1),
            onToggle: toggled.add,
            onPickTime: () => picked++,
          ),
        ),
      );

      expect(find.text('Remind me to drink water'), findsOneWidget);
      expect(find.text('Quiet daytime notification'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);
      expect(find.text('Time'), findsNothing);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      expect(toggled, [true]);
      expect(picked, 0);
      expect(added, isEmpty);
    });

    testWidgets('keeps the water tap and the reminder switch apart', (
      tester,
    ) async {
      final toggled = <bool>[];
      var added = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _waterCard(
            onAdd: () => added++,
            onToggle: toggled.add,
            onPickTime: () {},
          ),
        ),
      );

      await tester.tap(find.bySemanticsIdentifier('lazy-water-card'));
      expect(added, 1);
      expect(toggled, isEmpty);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      expect(toggled, [true]);
      expect(added, 1);
    });

    testWidgets('shows the daily summary and the time row when on', (
      tester,
    ) async {
      final toggled = <bool>[];
      var picked = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _waterCard(
            reminder: const WaterReminder(enabled: true, hour: 14, minute: 15),
            onToggle: toggled.add,
            onPickTime: () => picked++,
          ),
        ),
      );

      expect(find.text('Remind me to drink water'), findsOneWidget);
      expect(find.text('Every day at 14:15'), findsOneWidget);
      expect(find.text('Quiet daytime notification'), findsNothing);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('14:15'), findsOneWidget);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await tester.tap(find.bySemanticsIdentifier(_reminderTime));
      expect(toggled, [false]);
      expect(picked, 1);
    });

    testWidgets('speaks Russian in both states', (tester) async {
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: _waterCard(onToggle: (_) {}, onPickTime: () {}),
        ),
      );
      expect(find.text('Напоминать пить воду'), findsOneWidget);
      expect(find.text('Тихое уведомление днём'), findsOneWidget);

      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('ru'),
          home: _waterCard(
            reminder: const WaterReminder(enabled: true, hour: 14, minute: 15),
            onToggle: (_) {},
            onPickTime: () {},
          ),
        ),
      );
      expect(find.text('Каждый день в 14:15'), findsOneWidget);
      expect(find.text('Время'), findsOneWidget);
      expect(find.text('14:15'), findsOneWidget);
    });

    testWidgets('ignores taps while the setting is being saved', (
      tester,
    ) async {
      var toggled = 0;
      var picked = 0;
      await tester.pumpWidget(
        lazyApp(
          locale: const Locale('en'),
          home: _waterCard(
            reminder: const WaterReminder(enabled: true, hour: 14, minute: 15),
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
          home: _waterCard(
            reminder: const WaterReminder(enabled: true, hour: 14, minute: 15),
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
            home: _waterCard(
              reminder: const WaterReminder(
                enabled: true,
                hour: 14,
                minute: 15,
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
            home: _waterCard(
              reminder: const WaterReminder(
                enabled: true,
                hour: 14,
                minute: 15,
              ),
              onToggle: (_) {},
              onPickTime: () {},
            ),
          ),
        );
        // MaterialApp cross-fades theme changes, so let the new theme land.
        await tester.pumpAndSettle();

        final title = _paragraphColor(tester, 'Remind me to drink water');
        expect(title, palette.textStrong);
        expect(_contrast(title!, palette.surface), greaterThanOrEqualTo(4.5));

        final subtitle = _paragraphColor(tester, 'Every day at 14:15');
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

        final timeValue = tester.widget<Text>(find.text('14:15'));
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

  group('NotificationService water reminder', () {
    late FakeNotificationPlatform platform;

    setUp(() {
      platform = FakeNotificationPlatform()..install();
      addTearDown(platform.uninstall);
    });

    final en = lookupS(const Locale('en'));

    test('schedules a quiet daily reminder at the chosen local time', () async {
      await _scheduleWaterAt(NotificationService(), 14, 15, en);

      expect(platform.pending.keys, [_waterNotificationId]);
      final pending = platform.pending[_waterNotificationId]!;
      expect(pending['title'], en.lazyWaterReminderNotificationTitle);
      expect(pending['body'], en.lazyWaterReminderNotificationBody);
      // Daily repeat at the same wall-clock time.
      expect(pending['matchDateTimeComponents'], DateTimeComponents.time.index);
      final scheduled = _scheduledAt(platform, _waterNotificationId);
      expect(scheduled.hour, 14);
      expect(scheduled.minute, 15);

      final specifics = pending['platformSpecifics'] as Map;
      expect(specifics['channelId'], 'water_reminder');
      expect(specifics['channelName'], en.lazyWaterReminderChannelName);
      expect(
        specifics['channelDescription'],
        en.lazyWaterReminderChannelDescription,
      );
      // Quiet: low importance and low priority, no heads-up popup.
      expect(specifics['importance'], Importance.low.value);
      expect(specifics['priority'], Priority.low.value);
    });

    test('a second time replaces the pending reminder in place', () async {
      final service = NotificationService();
      await _scheduleWaterAt(service, 12, 0, en);
      final first = _scheduledAt(platform, _waterNotificationId);

      await _scheduleWaterAt(service, 8, 30, en);

      expect(platform.pending.keys, [_waterNotificationId]);
      final second = _scheduledAt(platform, _waterNotificationId);
      expect(second, isNot(first));
      expect(second.hour, 8);
      expect(second.minute, 30);
    });

    test('lives next to the habit reminder without touching it', () async {
      final service = NotificationService();
      await _scheduleHabitAt(service, 19, 0, en);
      await _scheduleWaterAt(service, 12, 0, en);

      expect(
        platform.pending.keys,
        containsAll([_habitNotificationId, _waterNotificationId]),
      );
      final habit = platform.pending[_habitNotificationId]!;
      expect(
        (habit['platformSpecifics'] as Map)['channelId'],
        'habit_reminder',
      );
      final water = platform.pending[_waterNotificationId]!;
      expect(
        (water['platformSpecifics'] as Map)['channelId'],
        'water_reminder',
      );

      await service.cancelWaterReminder();

      expect(platform.pending.keys, [_habitNotificationId]);
    });

    test('cancelling removes only the water reminder', () async {
      final service = NotificationService();
      await _scheduleWaterAt(service, 12, 0, en);
      platform.pending[7] = {'id': 7};

      await service.cancelWaterReminder();

      expect(platform.pending.keys, [7]);
    });

    test('cancelAllScheduled takes the water reminder down too', () async {
      final service = NotificationService();
      await _scheduleWaterAt(service, 12, 0, en);

      await service.cancelAllScheduled();

      expect(platform.pending, isEmpty);
    });
  });

  group('LazyPage water reminder', () {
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
      locator.registerSingleton<GetWaterIntakeUsecase>(_FakeWater());
    });

    tearDown(() async {
      await locator.reset();
      if (docs.existsSync()) docs.deleteSync(recursive: true);
    });

    testWidgets('switching on schedules a daily 12:00 reminder and saves it', (
      tester,
    ) async {
      _installPlatform(platform);
      _registerNotifications(NotificationService());
      await _pumpLazyPage(tester);

      expect(find.bySemanticsIdentifier('lazy-water-card'), findsOneWidget);
      expect(find.text('Quiet daytime notification'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(platform.pending.keys, [_waterNotificationId]);
      final pending = platform.pending[_waterNotificationId]!;
      expect(pending['title'], 'A glass of water?');
      expect(
        pending['body'],
        'A few sips now and then. No need to count or rush.',
      );
      expect(pending['matchDateTimeComponents'], DateTimeComponents.time.index);
      final scheduled = _scheduledAt(platform, _waterNotificationId);
      expect(scheduled.hour, 12);
      expect(scheduled.minute, 0);
      final specifics = pending['platformSpecifics'] as Map;
      expect(specifics['channelId'], 'water_reminder');
      expect(specifics['channelName'], 'Water reminder');
      expect(
        specifics['channelDescription'],
        'Daily reminder to drink some water',
      );
      expect(specifics['importance'], Importance.low.value);
      expect(specifics['priority'], Priority.low.value);

      expect(find.text('Every day at 12:00'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsOneWidget);
      expect(find.text('Time'), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(_settings(docs)['waterReminder'], {'on': true, 'h': 12, 'm': 0});
      expect(tester.takeException(), isNull);
    });

    testWidgets('switching off cancels the notification and remembers it', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'waterReminder': {'on': true, 'h': 14, 'm': 15},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleWaterAt(service, 14, 15, en));
      await tester.runAsync(() => _scheduleHabitAt(service, 19, 0, en));
      platform.pending[7] = {'id': 7};
      await _pumpLazyPage(tester);

      expect(find.text('Every day at 14:15'), findsOneWidget);
      expect(find.text('14:15'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(platform.pending.containsKey(_waterNotificationId), isFalse);
      expect(platform.pending.keys, containsAll([_habitNotificationId, 7]));
      expect(find.text('Quiet daytime notification'), findsOneWidget);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(_settings(docs)['waterReminder'], {'on': false, 'h': 14, 'm': 15});
    });

    testWidgets('denied permission leaves the switch off and says why', (
      tester,
    ) async {
      _installPlatform(platform);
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
      expect(find.text('Quiet daytime notification'), findsOneWidget);
      expect(_settings(docs)['waterReminder'], {'on': false, 'h': 12, 'm': 0});
    });

    testWidgets('a failed schedule keeps the switch off and offers a retry', (
      tester,
    ) async {
      _installPlatform(platform);
      _registerNotifications(NotificationService());
      platform.failNextSchedule = true;
      await _pumpLazyPage(tester);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(find.text('Could not set up the reminder.'), findsOneWidget);
      expect(find.text('Try again'), findsOneWidget);
      expect(platform.pending, isEmpty);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.text('Quiet daytime notification'), findsOneWidget);
      // Nothing was saved, so the switch never claims a reminder that the
      // phone does not have.
      expect(_settings(docs).containsKey('waterReminder'), isFalse);

      // Let the snackbar slide in before reaching for its action.
      await tester.pumpAndSettle();
      await tester.tap(find.text('Try again'));
      await _settleDiskIo(tester);

      expect(platform.pending.keys, [_waterNotificationId]);
      expect(_scheduledAt(platform, _waterNotificationId).hour, 12);
      expect(find.text('Every day at 12:00'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(_settings(docs)['waterReminder'], {'on': true, 'h': 12, 'm': 0});
    });

    testWidgets('a new time picked in the dialog moves the notification', (
      tester,
    ) async {
      _installPlatform(platform);
      final en = lookupS(const Locale('en'));
      _writeSettings(docs, {
        'waterReminder': {'on': true, 'h': 12, 'm': 0},
      });
      final service = NotificationService();
      _registerNotifications(service);
      await tester.runAsync(() => _scheduleWaterAt(service, 12, 0, en));
      await _pumpLazyPage(tester, builder: _use24HourClock);

      expect(find.text('Every day at 12:00'), findsOneWidget);

      await _enterTime(tester, hour: '8', minute: '30');

      final scheduled = _scheduledAt(platform, _waterNotificationId);
      expect(scheduled.hour, 8);
      expect(scheduled.minute, 30);
      expect(_settings(docs)['waterReminder'], {'on': true, 'h': 8, 'm': 30});
      expect(find.text('Every day at 8:30'), findsOneWidget);
      expect(find.text('8:30'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('a non-map stored reminder falls back to the quiet off state', (
      tester,
    ) async {
      _installPlatform(platform);
      _writeSettings(docs, {'waterReminder': 'noon'});
      _registerNotifications(NotificationService());
      await _pumpLazyPage(tester);

      expect(find.text('Quiet daytime notification'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(find.bySemanticsIdentifier(_reminderTime), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('out-of-range stored times fall back to 12:00', (tester) async {
      _installPlatform(platform);
      _writeSettings(docs, {
        'waterReminder': {'on': true, 'h': 24, 'm': 75},
      });
      _registerNotifications(NotificationService());
      await _pumpLazyPage(tester);

      expect(find.text('Every day at 12:00'), findsOneWidget);
      expect(find.text('12:00'), findsOneWidget);
      expect(_reminderSwitchValue(tester), isTrue);
      expect(tester.takeException(), isNull);
    });

    testWidgets('turning the reminder off never asks for permission', (
      tester,
    ) async {
      _installPlatform(platform);
      final service = _DeniedNotifications();
      _writeSettings(docs, {
        'waterReminder': {'on': true, 'h': 14, 'm': 15},
      });
      _registerNotifications(service);
      await _pumpLazyPage(tester);

      await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
      await _settleDiskIo(tester);

      expect(service.cancels, 1);
      expect(service.requests, 0);
      expect(_reminderSwitchValue(tester), isFalse);
      expect(
        find.text(
          'Notifications are blocked. Allow them in your phone settings.',
        ),
        findsNothing,
      );
      expect(_settings(docs)['waterReminder'], {'on': false, 'h': 14, 'm': 15});
    });

    testWidgets(
      'a failed cancel keeps the switch on and the retry turns it off',
      (tester) async {
        _installPlatform(platform);
        final en = lookupS(const Locale('en'));
        _writeSettings(docs, {
          'waterReminder': {'on': true, 'h': 14, 'm': 15},
        });
        final service = NotificationService();
        _registerNotifications(service);
        await tester.runAsync(() => _scheduleWaterAt(service, 14, 15, en));
        platform.pending[7] = {'id': 7};
        await _pumpLazyPage(tester);
        platform.failNextCancel = true;

        await tester.tap(find.bySemanticsIdentifier(_reminderSwitch));
        await _settleDiskIo(tester);

        expect(find.text('Could not set up the reminder.'), findsOneWidget);
        expect(find.text('Try again'), findsOneWidget);
        expect(_reminderSwitchValue(tester), isTrue);
        expect(platform.pending.keys, containsAll([_waterNotificationId, 7]));
        expect(_settings(docs)['waterReminder'], {
          'on': true,
          'h': 14,
          'm': 15,
        });

        await tester.pumpAndSettle();
        await tester.tap(find.text('Try again'));
        await _settleDiskIo(tester);

        expect(platform.pending.containsKey(_waterNotificationId), isFalse);
        expect(platform.pending.containsKey(7), isTrue);
        expect(_reminderSwitchValue(tester), isFalse);
        expect(find.text('Quiet daytime notification'), findsOneWidget);
        expect(_settings(docs)['waterReminder'], {
          'on': false,
          'h': 14,
          'm': 15,
        });
      },
    );
  });
}
