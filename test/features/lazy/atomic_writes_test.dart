import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';

Directory _temp() {
  final dir = Directory.systemTemp.createTempSync('lazy_atomic_test');
  addTearDown(() {
    if (dir.existsSync()) dir.deleteSync(recursive: true);
  });
  return dir;
}

void main() {
  test('queued runs jobs for one path in order', () async {
    final dir = _temp();
    final path = File('${dir.path}${Platform.pathSeparator}order.json').path;
    final order = <int>[];
    await Future.wait([
      LazyData.queued(path, () async {
        await Future<void>.delayed(const Duration(milliseconds: 30));
        order.add(1);
      }),
      LazyData.queued(path, () async {
        order.add(2);
      }),
      LazyData.queued(path, () async {
        order.add(3);
      }),
    ]);
    expect(order, [1, 2, 3]);
  });

  test('failed job rejects caller and queue continues', () async {
    final dir = _temp();
    final path = File('${dir.path}${Platform.pathSeparator}queue.json').path;
    final first = LazyData.queued<void>(path, () async {
      throw StateError('boom');
    });
    final second = LazyData.queued(path, () async => 42);
    await expectLater(first, throwsStateError);
    expect(await second, 42);
  });

  test('writeAtomic replaces content and removes temp file', () async {
    final dir = _temp();
    final target = File('${dir.path}${Platform.pathSeparator}data.json');
    final tmp = File('${target.path}.tmp');

    await LazyData.writeAtomic(target, 'first');
    expect(await target.readAsString(), 'first');
    expect(await tmp.exists(), isFalse);

    await LazyData.writeAtomic(target, 'second');
    expect(await target.readAsString(), 'second');
    expect(await tmp.exists(), isFalse);
  });

  test('queued read-modify-write keeps every update', () async {
    final dir = _temp();
    final target = File('${dir.path}${Platform.pathSeparator}settings.json');

    Future<void> addKey(int i) => LazyData.queued(target.path, () async {
      final data = await target.exists()
          ? jsonDecode(await target.readAsString()) as Map<String, dynamic>
          : <String, dynamic>{};
      data['k$i'] = i;
      await LazyData.writeAtomic(target, jsonEncode(data));
    });

    await Future.wait([for (var i = 0; i < 10; i++) addKey(i)]);
    final data =
        jsonDecode(await target.readAsString()) as Map<String, dynamic>;
    expect(data.length, 10);
    expect(data.keys.toSet(), {for (var i = 0; i < 10; i++) 'k$i'});
  });
}
