import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/weight_health.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/lazy_weight');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  bool? permissionReply;
  Object? latestReply;

  setUp(() {
    calls.clear();
    permissionReply = true;
    latestReply = {
      'kilograms': 85.4,
      'timeMillis': DateTime(2026, 12, 26, 7, 30).millisecondsSinceEpoch,
    };
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'requestWeightReadPermission') return permissionReply;
      if (call.method == 'readLatestWeight') return latestReply;
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  group('parseLatestWeight', () {
    test('reads a valid answer as a local moment and kilograms', () {
      final moment = DateTime(2026, 12, 26, 7, 30);
      final parsed = parseLatestWeight({
        'kilograms': 85,
        'timeMillis': moment.millisecondsSinceEpoch,
      });

      expect(parsed, (time: moment, kilograms: 85.0));
    });

    test('accepts the plausible weight boundaries', () {
      final millis = DateTime(2026, 12, 26).millisecondsSinceEpoch;
      expect(
        parseLatestWeight({'kilograms': 20, 'timeMillis': millis})?.kilograms,
        20.0,
      );
      expect(
        parseLatestWeight({'kilograms': 500, 'timeMillis': millis})?.kilograms,
        500.0,
      );
    });

    test('rejects garbage without throwing', () {
      final millis = DateTime(2026, 12, 26).millisecondsSinceEpoch;
      final bad = <Object?>[
        null,
        'oops',
        [85.4, millis],
        <String, Object?>{},
        {'kilograms': '85.4', 'timeMillis': millis},
        {'kilograms': 85.4, 'timeMillis': '2026-12-26'},
        {'kilograms': 85.4, 'timeMillis': 1.5},
        {'kilograms': 85.4},
        {'timeMillis': millis},
        {'kilograms': 0, 'timeMillis': millis},
        {'kilograms': -70, 'timeMillis': millis},
        {'kilograms': 19.9, 'timeMillis': millis},
        {'kilograms': 500.1, 'timeMillis': millis},
        {'kilograms': double.nan, 'timeMillis': millis},
        {'kilograms': double.infinity, 'timeMillis': millis},
      ];

      for (final raw in bad) {
        expect(parseLatestWeight(raw), isNull, reason: '$raw');
      }
    });
  });

  group('HealthConnectWeightHealth', () {
    test('asks for weight permission through its own method', () async {
      final health = HealthConnectWeightHealth(channel: channel);

      expect(await health.requestPermission(), isTrue);
      expect(calls.single.method, 'requestWeightReadPermission');
    });

    test('treats a null permission answer as not granted', () async {
      permissionReply = null;
      final health = HealthConnectWeightHealth(channel: channel);

      expect(await health.requestPermission(), isFalse);
    });

    test('passes the date range and parses the latest weight', () async {
      final health = HealthConnectWeightHealth(channel: channel);
      final from = DateTime(2026, 9, 28);
      final to = DateTime(2026, 12, 28);

      final latest = await health.readLatestWeight(from: from, to: to);

      expect(latest?.kilograms, 85.4);
      expect(latest?.time, DateTime(2026, 12, 26, 7, 30));
      expect(calls.single.method, 'readLatestWeight');
      expect(calls.single.arguments, {
        'fromMillis': from.millisecondsSinceEpoch,
        'toMillis': to.millisecondsSinceEpoch,
      });
    });

    test('returns null when Health Connect has no weight', () async {
      latestReply = null;
      final health = HealthConnectWeightHealth(channel: channel);

      final latest = await health.readLatestWeight(
        from: DateTime(2026, 9, 28),
        to: DateTime(2026, 12, 28),
      );

      expect(latest, isNull);
    });
  });
}
