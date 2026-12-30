import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:local_notifier/local_notifier.dart';

import 'desktop_shell.dart';
import 'notification_sound.dart';
import 'push_service.dart';

bool _setup = false;

bool get _isDesktop =>
    !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

Future<void> showDesktopOrderNotification({
  required String id,
  required String title,
  required String body,
  int? orderId,
}) async {
  if (!_isDesktop) return;
  try {
    if (!_setup) {
      _setup = true;
      await localNotifier.setup(appName: 'ByDerr');
    }
    final notification = LocalNotification(
      identifier: id,
      title: title,
      body: body,
      silent: true,
    );
    notification.onClick = () {
      NotificationSound.stopOrderLoop();
      DesktopShell.instance.showWindow();
      if (orderId != null) {
        PushService.orderToOpen.value = orderId;
      }
    };
    await notification.show();
  } catch (_) {}
}
