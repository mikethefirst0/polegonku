import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/features/lazy/steps_health.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('test/lazy_steps');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];
  bool? permissionReply;

  setUp(() {
    calls.clear();
    permissionReply = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'requestStepsReadPermission') return permissionReply;
      if (call.method == 'readDailySteps') {
        final from = call.arguments['fromMillis'] as int;
        return [
          [from, 1500],
        ];
      }
      return null;
    });
  });

  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  test('asks for steps permission through its own method', () async {
    final health = HealthConnectStepsHealth(channel: channel);

    expect(await health.requestPermission(), isTrue);
    expect(calls.single.method, 'requestStepsReadPermission');
  });

  test('treats a null permission answer as not granted', () async {
    permissionReply = null;
    final health = HealthConnectStepsHealth(channel: channel);

    expect(await health.requestPermission(), isFalse);
  });

  test('passes the date range and parses the daily totals', () async {
    final health = HealthConnectStepsHealth(channel: channel);
    final from = DateTime(2026, 12, 21);
    final to = DateTime(2026, 12, 28);

    final days = await health.readDailySteps(from: from, to: to);

    expect(days, [(day: from, steps: 1500)]);
    expect(calls.single.method, 'readDailySteps');
    expect(calls.single.arguments, {
      'fromMillis': from.millisecondsSinceEpoch,
      'toMillis': to.millisecondsSinceEpoch,
    });
  });
}
