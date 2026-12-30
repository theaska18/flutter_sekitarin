import 'dart:async';

import 'package:just_audio/just_audio.dart';

/// Plays the bundled order chime, repeating for up to 45 seconds or until the
/// user interacts (tap/click) so unhandled orders keep alerting.
class NotificationSound {
  static AudioPlayer? _player;
  static Timer? _stopTimer;
  static bool _looping = false;

  static Future<void> startOrderLoop() async {
    _looping = true;
    try {
      final player = _player ??= AudioPlayer();
      await player.stop();
      await player.setAsset('assets/sounds/order_chime_loop.wav');
      await player.setLoopMode(LoopMode.one);
      await player.play();
      _stopTimer?.cancel();
      _stopTimer = Timer(const Duration(seconds: 45), () {
        unawaited(stopOrderLoop());
      });
    } catch (_) {}
  }

  static Future<void> stopOrderLoop() async {
    if (!_looping && _stopTimer == null) return;
    _looping = false;
    _stopTimer?.cancel();
    _stopTimer = null;
    try {
      await _player?.stop();
    } catch (_) {}
  }

  static Future<void> playOrder() => startOrderLoop();
}
