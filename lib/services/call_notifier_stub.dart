/// No-op notifier for mobile/desktop (incoming calls are shown in-app and, on
/// mobile, through CallKit).
Future<void> showCallNotification({
  required String id,
  required String title,
  required String body,
}) async {}

Future<void> closeCallNotification(String id) async {}

void clearCallActionUrl() {}
