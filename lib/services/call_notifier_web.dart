import 'dart:js_interop';

import 'package:web/web.dart' as web;

final Map<String, web.Notification> _active = {};

/// Shows a browser notification for an incoming call (when the tab is in the
/// background or the user allowed notifications).
Future<void> showCallNotification({
  required String id,
  required String title,
  required String body,
}) async {
  try {
    var permission = web.Notification.permission;
    if (permission == 'default') {
      permission = (await web.Notification.requestPermission().toDart).toDart;
    }
    if (permission != 'granted') return;
    await closeCallNotification(id);
    final notification = web.Notification(
      title,
      web.NotificationOptions(
        body: body,
        tag: id,
        requireInteraction: true,
      ),
    );
    notification.onclick = ((web.Event _) {
      try {
        web.window.focus();
        notification.close();
      } catch (_) {}
    }).toJS;
    _active[id] = notification;
  } catch (_) {
    // Notifications are best-effort.
  }
}

Future<void> closeCallNotification(String id) async {
  final existing = _active.remove(id);
  if (existing == null) return;
  try {
    existing.close();
  } catch (_) {}
}

/// Removes ?call_action=... from the address bar after handling it.
void clearCallActionUrl() {
  try {
    web.window.history.replaceState(null, '', '/');
  } catch (_) {}
}
