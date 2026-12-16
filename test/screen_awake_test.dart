import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/services/screen_awake.dart';

void main() {
  test('screen stays on until the last holder releases it', () async {
    final calls = <bool>[];
    TestWidgetsFlutterBinding.ensureInitialized();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(
      const MethodChannel('sekitarin/picture_in_picture'),
      (call) async {
        if (call.method == 'keepScreenOn') {
          calls.add((call.arguments as Map)['enable'] as bool);
        }
        return true;
      },
    );
    await ScreenAwake.acquire('a');
    await ScreenAwake.acquire('b');
    await ScreenAwake.release('a');
    expect(ScreenAwake.isHeld, isTrue);
    await ScreenAwake.release('b');
    expect(ScreenAwake.isHeld, isFalse);
    expect(calls, [true, false]);
  });
}
