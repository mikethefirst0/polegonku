import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:flutter_timezone/flutter_timezone.dart';
import 'package:logging/logging.dart';
import 'package:timezone/data/latest_all.dart' as tz;
import 'package:timezone/timezone.dart' as tz;

/// #312: Service for scheduling daily meal reminder notifications.
class NotificationService {
  static const int _dailyReminderId = 0;
  static const int _fastingCompleteId = 1;
  // Channel IDs are stable, locale-independent handles the OS keys each
  // channel by — they must never be translated. The user-facing channel
  // name and description are passed in localized by the caller (see
  // scheduleDailyReminder / scheduleFastingComplete), since they surface in
  // the system notification settings.
  static const String _channelId = 'daily_reminder';
  static const String _fastingChannelId = 'fasting_complete';
  static const int _moveBaseId = 100;
  static const String _moveChannelId = 'move_reminder';
  static const int _weighReminderId = 90;
  static const String _weighChannelId = 'weigh_reminder';
  static const int _habitReminderId = 92;
  static const String _habitChannelId = 'habit_reminder';
  static const int _waterReminderId = 93;
  static const String _waterChannelId = 'water_reminder';
  static const int _hungerPauseId = 95;
  static const String _hungerPauseChannelId = 'hunger_pause';

  final _log = Logger('NotificationService');
  final FlutterLocalNotificationsPlugin _plugin =
      FlutterLocalNotificationsPlugin();

  bool _initialized = false;

  /// Initializes the plugin. Must be called before any other method.
  Future<void> initialize() async {
    if (_initialized) return;
    tz.initializeTimeZones();
    final timeZone = await FlutterTimezone.getLocalTimezone();
    tz.setLocalLocation(tz.getLocation(timeZone.identifier));

    const androidSettings = AndroidInitializationSettings(
      '@mipmap/ic_launcher',
    );
    const iosSettings = DarwinInitializationSettings(
      requestAlertPermission: false,
      requestBadgePermission: false,
      requestSoundPermission: false,
    );
    const initSettings = InitializationSettings(
      android: androidSettings,
      iOS: iosSettings,
    );

    await _plugin.initialize(settings: initSettings);
    _initialized = true;
    _log.fine('NotificationService initialized');
  }

  /// Requests the OS notification permission (Android 13+ / iOS).
  Future<bool> requestPermission() async {
    final android = _plugin
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >();
    if (android != null) {
      final granted = await android.requestNotificationsPermission();
      return granted ?? false;
    }
    final ios = _plugin
        .resolvePlatformSpecificImplementation<
          IOSFlutterLocalNotificationsPlugin
        >();
    if (ios != null) {
      final granted = await ios.requestPermissions(
        alert: true,
        badge: true,
        sound: true,
      );
      return granted ?? false;
    }
    return false;
  }

  /// Schedules a daily recurring notification at [hour]:[minute], replacing
  /// the one already pending.
  ///
  /// Deliberately no cancel first (#1389): if `zonedSchedule` then failed,
  /// the user would be left with no reminder while the setting still read
  /// on. Scheduling under the same id replaces the pending one on both
  /// platforms. On Android the alarm's `PendingIntent` is keyed by the id
  /// (`getBroadcast` with `FLAG_UPDATE_CURRENT`, and `AlarmManager` drops an
  /// earlier alarm for an equal intent), and the plugin's cache of scheduled
  /// notifications only swaps the old entry for the new one once the alarm
  /// is set. On iOS the plugin adds a `UNNotificationRequest` whose
  /// identifier is the id, and a request matching a pending one replaces it.
  Future<void> scheduleDailyReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    await _ensureInitialized();

    final androidDetails = AndroidNotificationDetails(
      _channelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const iosDetails = DarwinNotificationDetails();
    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    final scheduledDate = computeNextOccurrence(
      tz.TZDateTime.now(tz.local),
      hour,
      minute,
    );

    await _plugin.zonedSchedule(
      id: _dailyReminderId,
      title: title,
      body: body,
      scheduledDate: scheduledDate,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
    _log.fine('Daily reminder scheduled at $hour:$minute');
  }

  /// Cancels any pending daily reminder.
  Future<void> cancelDailyReminder() async {
    await _ensureInitialized();
    await _plugin.cancel(id: _dailyReminderId);
    _log.fine('Daily reminder cancelled');
  }

  /// Whether the OS holds a daily reminder right now.
  Future<bool> isDailyReminderPending() async {
    await _ensureInitialized();
    final pending = await _plugin.pendingNotificationRequests();
    return pending.any((request) => request.id == _dailyReminderId);
  }

  /// Schedules a one-shot notification for the moment a fasting session is
  /// expected to reach its target. The OS owns delivery from here, so the
  /// app doesn't need to be running. Calling this twice replaces the
  /// previously-scheduled ping.
  Future<void> scheduleFastingComplete({
    required DateTime when,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    await _ensureInitialized();
    await _plugin.cancel(id: _fastingCompleteId);

    final scheduled = tz.TZDateTime.from(when, tz.local);
    final androidDetails = AndroidNotificationDetails(
      _fastingChannelId,
      channelName,
      channelDescription: channelDescription,
      importance: Importance.defaultImportance,
      priority: Priority.defaultPriority,
    );
    const iosDetails = DarwinNotificationDetails();
    final details = NotificationDetails(
      android: androidDetails,
      iOS: iosDetails,
    );

    await _plugin.zonedSchedule(
      id: _fastingCompleteId,
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    _log.fine('Fasting-complete notification scheduled for $scheduled');
  }

  /// Cancels any pending fasting-complete notification.
  Future<void> cancelFastingComplete() async {
    await _ensureInitialized();
    await _plugin.cancel(id: _fastingCompleteId);
    _log.fine('Fasting-complete notification cancelled');
  }

  /// «Полегоньку»: одноразовое уведомление об окончании десятиминутной паузы
  /// перед едой. Пока приложение свёрнуто или закрыто, напоминает, что время
  /// вышло и можно решить спокойно. Повторный вызов заменяет прежнее.
  Future<void> scheduleHungerPauseEnd({
    required DateTime when,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    await _ensureInitialized();
    await _plugin.cancel(id: _hungerPauseId);

    final scheduled = tz.TZDateTime.from(when, tz.local);
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _hungerPauseChannelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.defaultImportance,
        priority: Priority.defaultPriority,
      ),
      iOS: const DarwinNotificationDetails(),
    );

    await _plugin.zonedSchedule(
      id: _hungerPauseId,
      title: title,
      body: body,
      scheduledDate: scheduled,
      notificationDetails: details,
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
    );
    _log.fine('Hunger-pause notification scheduled for $scheduled');
  }

  /// Cancels any pending hunger-pause notification.
  Future<void> cancelHungerPauseEnd() async {
    await _ensureInitialized();
    await _plugin.cancel(id: _hungerPauseId);
    _log.fine('Hunger-pause notification cancelled');
  }

  /// «Полегоньку»: ежедневные напоминания размяться, по одному на каждый час
  /// из [hours]. Идентификаторы 100 + час, поэтому повторный вызов заменяет
  /// прежнее расписание, а часы вне списка снимаются.
  Future<void> scheduleMoveReminders({
    required List<int> hours,
    required String title,
    required String Function(int hour) bodyFor,
    required String channelName,
    required String channelDescription,
  }) async {
    await _ensureInitialized();
    final details = NotificationDetails(
      android: AndroidNotificationDetails(
        _moveChannelId,
        channelName,
        channelDescription: channelDescription,
        importance: Importance.low,
        priority: Priority.low,
      ),
      iOS: const DarwinNotificationDetails(),
    );
    final now = tz.TZDateTime.now(tz.local);
    for (var hour = 0; hour < 24; hour++) {
      final id = _moveBaseId + hour;
      if (!hours.contains(hour)) {
        await _plugin.cancel(id: id);
        continue;
      }
      await _plugin.zonedSchedule(
        id: id,
        title: title,
        body: bodyFor(hour),
        scheduledDate: computeNextOccurrence(now, hour, 0),
        notificationDetails: details,
        androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
        matchDateTimeComponents: DateTimeComponents.time,
      );
    }
    _log.fine('Move reminders scheduled for hours $hours');
  }

  /// Снимает все напоминания размяться.
  Future<void> cancelMoveReminders() async {
    await _ensureInitialized();
    for (var hour = 0; hour < 24; hour++) {
      await _plugin.cancel(id: _moveBaseId + hour);
    }
  }

  /// «Полегоньку»: ежедневное напоминание взвеситься. Один идентификатор,
  /// поэтому повторный вызов заменяет прежнее время.
  Future<void> scheduleWeighReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) => _scheduleDaily(
    id: _weighReminderId,
    channelId: _weighChannelId,
    logLabel: 'Weigh-in reminder',
    hour: hour,
    minute: minute,
    title: title,
    body: body,
    channelName: channelName,
    channelDescription: channelDescription,
  );

  Future<void> cancelWeighReminder() => _cancel(_weighReminderId);

  /// «Полегоньку»: ежедневное напоминание отметить привычку недели. Один
  /// идентификатор, поэтому повторный вызов заменяет прежнее время.
  Future<void> scheduleHabitReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) => _scheduleDaily(
    id: _habitReminderId,
    channelId: _habitChannelId,
    logLabel: 'Habit reminder',
    hour: hour,
    minute: minute,
    title: title,
    body: body,
    channelName: channelName,
    channelDescription: channelDescription,
  );

  Future<void> cancelHabitReminder() => _cancel(_habitReminderId);

  /// «Полегоньку»: ежедневное напоминание выпить воды. Один идентификатор,
  /// поэтому повторный вызов заменяет прежнее время.
  Future<void> scheduleWaterReminder({
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) => _scheduleDaily(
    id: _waterReminderId,
    channelId: _waterChannelId,
    logLabel: 'Water reminder',
    hour: hour,
    minute: minute,
    title: title,
    body: body,
    channelName: channelName,
    channelDescription: channelDescription,
  );

  Future<void> cancelWaterReminder() => _cancel(_waterReminderId);

  /// Общий путь ежедневных тихих напоминаний вкладки «Легко»: у каждого свой
  /// идентификатор и канал, низкая важность и повтор каждый день в одно и то
  /// же время.
  Future<void> _scheduleDaily({
    required int id,
    required String channelId,
    required String logLabel,
    required int hour,
    required int minute,
    required String title,
    required String body,
    required String channelName,
    required String channelDescription,
  }) async {
    await _ensureInitialized();
    await _plugin.zonedSchedule(
      id: id,
      title: title,
      body: body,
      scheduledDate: computeNextOccurrence(
        tz.TZDateTime.now(tz.local),
        hour,
        minute,
      ),
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          channelId,
          channelName,
          channelDescription: channelDescription,
          importance: Importance.low,
          priority: Priority.low,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
      androidScheduleMode: AndroidScheduleMode.inexactAllowWhileIdle,
      matchDateTimeComponents: DateTimeComponents.time,
    );
    _log.fine('$logLabel scheduled for $hour:$minute');
  }

  Future<void> _cancel(int id) async {
    await _ensureInitialized();
    await _plugin.cancel(id: id);
  }

  /// Cancels every notification this app has scheduled.
  ///
  /// For the delete-all path, which must not leave an alarm behind that
  /// outlives the record of it. Deliberately not a list of the ids above: a
  /// notification added later would not be on such a list, and the omission
  /// would surface as a ping on a stranger's phone weeks afterwards rather
  /// than as anything a test or a reviewer would catch. `cancelAll` reaches
  /// only this app's own notifications.
  Future<void> cancelAllScheduled() async {
    await _ensureInitialized();
    await _plugin.cancelAll();
    _log.fine('All scheduled notifications cancelled');
  }

  Future<void> _ensureInitialized() async {
    if (!_initialized) await initialize();
  }

  /// Returns the next [tz.TZDateTime] at [hour]:[minute] in the same location
  /// as [now]. If today's slot has already passed (or matches `now` exactly),
  /// rolls forward to the next day. Pure function — extracted from
  /// [scheduleDailyReminder] so it can be unit-tested across timezones / DST
  /// transitions without touching the notification plugin.
  static tz.TZDateTime computeNextOccurrence(
    tz.TZDateTime now,
    int hour,
    int minute,
  ) {
    var scheduled = tz.TZDateTime(
      now.location,
      now.year,
      now.month,
      now.day,
      hour,
      minute,
    );
    if (!scheduled.isAfter(now)) {
      scheduled = scheduled.add(const Duration(days: 1));
    }
    return scheduled;
  }
}
