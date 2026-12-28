import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:opennutritracker/core/utils/lazy_data.dart';
import 'package:opennutritracker/features/lazy/photo_store.dart';

const _pathProvider = MethodChannel('plugins.flutter.io/path_provider');
const _imagePicker = MethodChannel('plugins.flutter.io/image_picker');

/// A photo Android dropped when it killed the app with the camera open:
/// image_picker hands it over once on the next launch, via `retrieve`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late Directory docs;
  late Directory photos;
  late List<MethodCall> calls;

  setUp(() {
    docs = Directory.systemTemp.createTempSync('lost_capture_test');
    photos = Directory(
      '${docs.path}${Platform.pathSeparator}${LazyData.photoDirName}',
    );
    calls = [];
    messenger.setMockMethodCallHandler(
      _pathProvider,
      (call) async =>
          call.method == 'getApplicationDocumentsDirectory' ? docs.path : null,
    );
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(_pathProvider, null);
    messenger.setMockMethodCallHandler(_imagePicker, null);
    debugDefaultTargetPlatformOverride = null;
    if (docs.existsSync()) docs.deleteSync(recursive: true);
  });

  void serveLost(Future<Object?> Function(MethodCall call) handler) {
    messenger.setMockMethodCallHandler(_imagePicker, (call) async {
      calls.add(call);
      return handler(call);
    });
  }

  File shot() =>
      File('${docs.path}${Platform.pathSeparator}shot.jpg')
        ..writeAsBytesSync([1, 2, 3]);

  test('moves a lost camera photo from the cache into the diary', () async {
    final lost = shot();
    serveLost(
      (call) async => call.method == 'retrieve'
          ? {'path': lost.path, 'type': 'image'}
          : null,
    );

    final before = LazyData.changed.value;
    expect(await PhotoDiary.recoverLost(), isTrue);

    expect(calls.single.method, 'retrieve');
    final stored = photos.listSync().whereType<File>().toList();
    expect(stored, hasLength(1));
    expect(stored.single.readAsBytesSync(), [1, 2, 3]);
    expect(await PhotoDiary.list(), hasLength(1));
    expect(LazyData.changed.value, before + 1);
  });

  test('returns false and stores nothing when no photo was lost', () async {
    serveLost((call) async => null);

    final before = LazyData.changed.value;
    expect(await PhotoDiary.recoverLost(), isFalse);

    expect(calls.single.method, 'retrieve');
    expect(photos.existsSync(), isFalse);
    expect(LazyData.changed.value, before);
  });

  test(
    'returns false when the lost capture is an error, not a photo',
    () async {
      serveLost(
        (call) async => {
          'errorCode': 'camera_access_denied',
          'errorMessage': 'denied',
          'type': 'image',
        },
      );

      expect(await PhotoDiary.recoverLost(), isFalse);
      expect(photos.existsSync(), isFalse);
    },
  );

  test('ignores a lost video', () async {
    final lost = shot();
    serveLost((call) async => {'path': lost.path, 'type': 'video'});

    expect(await PhotoDiary.recoverLost(), isFalse);
    expect(photos.existsSync(), isFalse);
  });

  test('returns false instead of throwing when the plugin fails', () async {
    serveLost((call) async => throw PlatformException(code: 'channel-error'));

    expect(await PhotoDiary.recoverLost(), isFalse);
    expect(photos.existsSync(), isFalse);
  });

  test('asks nothing on a platform without lost-data support', () async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    serveLost((call) async => {'path': shot().path, 'type': 'image'});

    expect(await PhotoDiary.recoverLost(), isFalse);
    expect(calls, isEmpty);
    expect(photos.existsSync(), isFalse);
  });
}
