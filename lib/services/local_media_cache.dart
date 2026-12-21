import 'dart:io';

import 'package:path_provider/path_provider.dart';

/// Removes persisted media (profile/chat images) for the signed-out user.
class LocalMediaCache {
  const LocalMediaCache._();

  static Future<void> clear() async {
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory(
        '${base.path}${Platform.pathSeparator}img_cache',
      );
      if (await dir.exists()) {
        await dir.delete(recursive: true);
      }
    } catch (_) {
      // Best effort cleanup.
    }
  }
}
