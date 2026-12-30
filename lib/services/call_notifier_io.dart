import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:local_notifier/local_notifier.dart';

import 'call_service.dart';
import 'desktop_shell.dart';

final Map<String, LocalNotification> _active = {};
bool _desktopSetup = false;

bool get _isDesktop =>
    !kIsWeb && (Platform.isMacOS || Platform.isWindows || Platform.isLinux);

Future<void> _ensureSetup() async {
  if (_desktopSetup) return;
  _desktopSetup = true;
  await localNotifier.setup(appName: 'ByDerr');
}

/// Shows a native desktop notification for an incoming call while the app is
/// running in the background/tray.
Future<void> showCallNotification({
  required String id,
  required String title,
  required String body,
}) async {
  if (!_isDesktop) return;
  try {
    await _ensureSetup();
    await closeCallNotification(id);
    final callId = int.tryParse(id.replaceFirst('call-', ''));
    final notification = LocalNotification(
      identifier: id,
      title: title,
      body: body,
      actions: [
        LocalNotificationAction(text: 'Tolak'),
        LocalNotificationAction(text: 'Terima'),
      ],
    );
    notification.onClick = () {
      DesktopShell.instance.showWindow();
    };
    notification.onClickAction = (index) {
      DesktopShell.instance.showWindow();
      if (callId == null) return;
      if (index == 0) {
        CallService.instance.declineIncomingCall(callId);
      } else if (index == 1) {
        CallService.instance.acceptIncomingCall(callId);
      }
    };
    _active[id] = notification;
    await notification.show();
  } catch (_) {
    // Native notifications are best-effort.
  }
}

Future<void> closeCallNotification(String id) async {
  final existing = _active.remove(id);
  if (existing == null) return;
  try {
    await existing.destroy();
  } catch (_) {}
}

void clearCallActionUrl() {}
