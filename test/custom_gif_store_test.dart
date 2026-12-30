import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:sekitar_app/services/custom_gif_store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tempDir;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    tempDir = await Directory.systemTemp.createTemp('sekitar_gif_test_');
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      (call) async => tempDir.path,
    );
  });

  tearDown(() async {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('plugins.flutter.io/path_provider'),
      null,
    );
    if (await tempDir.exists()) await tempDir.delete(recursive: true);
  });

  test('stores, lists and removes a local custom GIF', () async {
    final source = File('${tempDir.path}/picked.gif');
    await source.writeAsBytes(const [0x47, 0x49, 0x46, 0x38, 0x39, 0x61]);

    final added = await CustomGifStore.add(
      sourcePath: source.path,
      name: 'funny',
    );
    expect(added.name, 'funny.gif');
    expect(added.path, isNotNull);
    expect(File(added.path!).existsSync(), isTrue);

    final items = await CustomGifStore.load();
    expect(items, hasLength(1));
    expect(items.first.id, added.id);
    expect(items.first.name, 'funny.gif');

    await CustomGifStore.remove(items.first);
    expect(await CustomGifStore.load(), isEmpty);
    expect(File(added.path!).existsSync(), isFalse);
  });
}
