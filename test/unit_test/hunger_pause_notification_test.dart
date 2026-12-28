import 'package:flutter/widgets.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/notification_service.dart';
import 'package:opennutritracker/generated/l10n.dart';
import 'package:timezone/data/latest_all.dart' as tzdata;

import '../helpers/fake_notification_platform.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(tzdata.initializeTimeZones);

  late FakeNotificationPlatform platform;
  setUp(() => (platform = FakeNotificationPlatform()).install());
  tearDown(() => platform.uninstall());

  final en = lookupS(const Locale('en'));
  final ru = lookupS(const Locale('ru'));

  Future<void> schedule(NotificationService service, DateTime when, S s) =>
      service.scheduleHungerPauseEnd(
        when: when,
        title: s.lazyHungerPauseNotificationTitle,
        body: s.lazyHungerPauseNotificationBody,
        channelName: s.lazyHungerPauseChannelName,
        channelDescription: s.lazyHungerPauseChannelDescription,
      );

  test('schedules one one-shot reminder on its own channel', () async {
    final when = DateTime.now().add(const Duration(minutes: 10));
    await schedule(NotificationService(), when, en);

    expect(platform.pending.keys, [95]);
    final pending = platform.pending[95]!;
    expect(pending['title'], en.lazyHungerPauseNotificationTitle);
    expect(pending['body'], en.lazyHungerPauseNotificationBody);
    // One-shot: no daily repeat component.
    expect(pending.containsKey('matchDateTimeComponents'), isFalse);
    final specifics = pending['platformSpecifics'] as Map;
    expect(specifics['channelId'], 'hunger_pause');
    expect(specifics['channelName'], en.lazyHungerPauseChannelName);
    expect(
      specifics['channelDescription'],
      en.lazyHungerPauseChannelDescription,
    );
    expect(pending['scheduledDateTime'], isNotNull);
  });

  test('a second pause replaces the first reminder in place', () async {
    final service = NotificationService();
    final first = DateTime.now().add(const Duration(minutes: 10));
    await schedule(service, first, en);
    final firstDate = platform.pending[95]!['scheduledDateTime'];

    final second = first.add(const Duration(minutes: 5));
    await schedule(service, second, ru);

    expect(platform.pending.keys, [95]);
    expect(platform.pending[95]!['scheduledDateTime'], isNot(firstDate));
    expect(platform.pending[95]!['title'], ru.lazyHungerPauseNotificationTitle);
    expect(platform.pending[95]!['body'], ru.lazyHungerPauseNotificationBody);
    final specifics = platform.pending[95]!['platformSpecifics'] as Map;
    expect(specifics['channelName'], ru.lazyHungerPauseChannelName);
  });

  test('cancelling removes only the pause reminder', () async {
    final service = NotificationService();
    await schedule(
      service,
      DateTime.now().add(const Duration(minutes: 10)),
      en,
    );
    platform.pending[7] = {'id': 7};

    await service.cancelHungerPauseEnd();

    expect(platform.pending.keys, [7]);
  });

  test('cancelAllScheduled takes the pause reminder down too', () async {
    final service = NotificationService();
    await schedule(
      service,
      DateTime.now().add(const Duration(minutes: 10)),
      en,
    );

    await service.cancelAllScheduled();

    expect(platform.pending, isEmpty);
  });

  test('a failed schedule leaves nothing pending', () async {
    platform.failNextSchedule = true;
    await expectLater(
      schedule(
        NotificationService(),
        DateTime.now().add(const Duration(minutes: 10)),
        en,
      ),
      throwsA(anything),
    );
    expect(platform.pending, isEmpty);
  });
}
