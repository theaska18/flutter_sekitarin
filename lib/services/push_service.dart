import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../config.dart';
import '../core/client_platform.dart';
import '../l10n/ui_text.dart';
import 'notification_sound.dart';

@pragma('vm:entry-point')
Future<void> firebaseMessagingBackgroundHandler(RemoteMessage message) async {
  if (isDesktopClient) return;
  try {
    if (AppConfig.firebaseConfigured) {
      await Firebase.initializeApp(options: PushService.options);
    } else {
      await Firebase.initializeApp();
    }
  } catch (_) {
    // No Firebase configuration on this build.
  }
  try {
    final data = message.data;
    final kind = '${data['kind'] ?? ''}';
    if (kind.contains('order') || kind.contains('offer')) {
      // Orders are shown by the system as a high-priority notification using
      // the dedicated order channel and custom sound (Shopee-like).
      return;
    }
    final callEvent = data['call_event'];
    if (callEvent == 'incoming') {
      await _showBackgroundIncomingCall(data);
    } else if (callEvent == 'cancel') {
      final callId = data['call_id'];
      if (callId != null) {
        await FlutterCallkitIncoming.endCall('call-$callId');
      }
    }
  } catch (error) {
    debugPrint('Background call handling failed: $error');
  }
}

const _pushSupportedLocales = [
  'id', 'en', 'ms', 'th', 'es', 'zh', 'ar', 'ja', 'ko',
  'hi', 'vi', 'de', 'fr', 'pt', 'nl', 'fil',
];

/// Uses the language chosen in the app (persisted in SharedPreferences) for
/// CallKit labels and notifications; falls back to the device language.
Future<void> _applyBackgroundLocale() async {
  String? saved;
  try {
    final prefs = await SharedPreferences.getInstance();
    saved = prefs.getString('sekitar_locale');
  } catch (_) {}
  var code = PlatformDispatcher.instance.locale.languageCode;
  if (saved != null && saved != 'system' && saved.isNotEmpty) {
    code = saved;
  }
  if (code == 'tl') code = 'fil';
  if (!_pushSupportedLocales.contains(code)) code = 'en';
  UiText.languageCode = code;
}

Future<void> _showBackgroundIncomingCall(Map<String, dynamic> data) async {
  await _applyBackgroundLocale();
  final callId = data['call_id'];
  if (callId == null) return;
  final avatarId = int.tryParse('${data['caller_avatar_media_id'] ?? ''}');
  final params = CallKitParams(
    id: 'call-$callId',
    nameCaller:
        '${data['caller_name'] ?? UiText.global('Panggilan')}',
    appName: 'ByDerr Beta',
    avatar: avatarId != null && avatarId > 0
        ? '${AppConfig.absoluteUrl('/api/v1/media/$avatarId')}?v='
            '${DateTime.now().millisecondsSinceEpoch}'
        : null,
    handle:
        data['caller_handle'] != null && '${data['caller_handle']}'.isNotEmpty
            ? '@${data['caller_handle']}'
            : null,
    type: data['kind'] == 'video' ? 1 : 0,
    duration: 45000,
    extra: {
      'call_id': '$callId',
      'conversation_id': '${data['conversation_id'] ?? 0}',
      'kind': '${data['kind'] ?? 'voice'}',
      'room': '${data['room'] ?? ''}',
      'server_url': '${data['server_url'] ?? ''}',
      'token': '${data['token'] ?? ''}',
      'caller_name': '${data['caller_name'] ?? UiText.global('Panggilan')}',
      'ring_token': '${data['ring_token'] ?? ''}',
      'api_base_url': AppConfig.apiBaseUrl,
    },
    missedCallNotification: NotificationParams(
      showNotification: true,
      isShowCallback: true,
      subtitle: UiText.global('Panggilan tak terjawab'),
      callbackText: UiText.global('Hubungi lagi'),
    ),
    android: AndroidParams(
      isCustomNotification: true,
      isShowLogo: false,
      ringtonePath: 'system_ringtone_default',
      backgroundColor: '#1D4ED8',
      actionColor: '#1D4ED8',
      textAccept: UiText.global('Terima'),
      textDecline: UiText.global('Tolak'),
      incomingCallNotificationChannelName: UiText.global('Panggilan masuk'),
      missedCallNotificationChannelName:
          UiText.global('Panggilan tak terjawab'),
    ),
    ios: const IOSParams(
      handleType: 'generic',
      supportsVideo: true,
      maximumCallGroups: 1,
      maximumCallsPerCallGroup: 1,
      supportsHolding: false,
      supportsGrouping: false,
    ),
  );
  await FlutterCallkitIncoming.showCallkitIncoming(params);
  unawaited(_ackRinging(callId, data['ring_token']));
}

/// Tells the backend that the incoming notification is actually visible on
/// this device (the caller then shows "Berdering"). Runs in the background
/// isolate, so it uses the per-call token instead of the API session.
Future<void> _ackRinging(dynamic callId, dynamic ringToken) async {
  final id = int.tryParse('$callId');
  final token = '${ringToken ?? ''}';
  if (id == null || token.isEmpty) return;
  HttpClient? client;
  try {
    client = HttpClient();
    final request = await client.postUrl(
      Uri.parse(AppConfig.absoluteUrl('/api/v1/calls/$id/ringing')),
    );
    request.headers.contentType = ContentType.json;
    request.write(jsonEncode({'ring_token': token}));
    final response = await request.close();
    await response.drain<void>();
  } catch (_) {
    // Best effort.
  } finally {
    client?.close(force: true);
  }
}

/// FCM setup. When Firebase build-time values are absent the service is a
/// no-op so the app can still run without push credentials.
class PushService {
  static bool _initialized = false;
  static final _foreground = StreamController<RemoteMessage>.broadcast();
  static final _tokenRefreshes = StreamController<String>.broadcast();

  /// Conversation requested from a tapped system notification.
  static final ValueNotifier<int?> conversationToOpen = ValueNotifier(null);
  static final ValueNotifier<int?> orderToOpen = ValueNotifier(null);

  static bool get configured => AppConfig.firebaseConfigured;

  static bool get ready => _initialized;

  static Future<void> _initializeFirebase() async {
    if (AppConfig.firebaseConfigured) {
      await Firebase.initializeApp(options: options);
      return;
    }
    // Uses android/app/google-services.json (Android) or
    // GoogleService-Info.plist (iOS) when build-time values are absent.
    await Firebase.initializeApp();
  }

  static FirebaseOptions get options => FirebaseOptions(
        apiKey: AppConfig.firebaseApiKey,
        appId: AppConfig.firebaseAppId,
        messagingSenderId: AppConfig.firebaseMessagingSenderId,
        projectId: AppConfig.firebaseProjectId,
        storageBucket: AppConfig.firebaseStorageBucket.isEmpty
            ? null
            : AppConfig.firebaseStorageBucket,
        iosBundleId: AppConfig.firebaseIosBundleId,
      );

  static Stream<RemoteMessage> get foregroundMessages => _foreground.stream;
  static Stream<String> get tokenRefreshes => _tokenRefreshes.stream;

  static Future<void> initialize() async {
    if (kIsWeb) {
      await _initializeWeb();
      return;
    }
    if (isDesktopClient) return;
    if (_initialized) return;
    try {
      await _initializeFirebase();
      final messaging = FirebaseMessaging.instance;
      await messaging.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      await messaging.setForegroundNotificationPresentationOptions(
        alert: true,
        badge: true,
        sound: true,
      );
      FirebaseMessaging.onBackgroundMessage(
        firebaseMessagingBackgroundHandler,
      );
      FirebaseMessaging.onMessage.listen((message) {
        final kind = '${message.data['kind'] ?? ''}';
        if (kind.contains('order') || kind.contains('offer')) {
          unawaited(NotificationSound.startOrderLoop());
        }
        _foreground.add(message);
      });
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpened);
      final initial = await messaging.getInitialMessage();
      if (initial != null) _handleOpened(initial);
      messaging.onTokenRefresh.listen(_tokenRefreshes.add);
      _initialized = true;
    } catch (error) {
      debugPrint('Push initialization failed: $error');
    }
  }

  /// Web Push via Firebase JS SDK (FCM). The service worker
  /// `firebase-messaging-sw.js` displays notifications when the tab is closed
  /// or in the background.
  static Future<void> _initializeWeb() async {
    if (_initialized || !AppConfig.firebaseWebConfigured) return;
    try {
      await Firebase.initializeApp(
        options: FirebaseOptions(
          apiKey: AppConfig.firebaseWebApiKey,
          appId: AppConfig.firebaseWebAppId,
          messagingSenderId: AppConfig.firebaseWebMessagingSenderId,
          projectId: AppConfig.firebaseWebProjectId,
          authDomain: AppConfig.firebaseAuthDomain,
          storageBucket: AppConfig.firebaseStorageBucket.isNotEmpty
              ? AppConfig.firebaseStorageBucket
              : '${AppConfig.firebaseWebProjectId}.firebasestorage.app',
        ),
      );
      final messaging = FirebaseMessaging.instance;
      try {
        await messaging.setForegroundNotificationPresentationOptions(
          alert: true,
          badge: true,
          sound: true,
        );
      } catch (_) {}
      FirebaseMessaging.onMessage.listen((message) {
        final kind = '${message.data['kind'] ?? ''}';
        if (kind.contains('order') || kind.contains('offer')) {
          unawaited(NotificationSound.startOrderLoop());
        }
        _foreground.add(message);
      });
      FirebaseMessaging.onMessageOpenedApp.listen(_handleOpened);
      final initial = await messaging.getInitialMessage();
      if (initial != null) _handleOpened(initial);
      messaging.onTokenRefresh.listen(_tokenRefreshes.add);
      _initialized = true;
    } catch (error) {
      debugPrint('Web push initialization failed: $error');
    }
  }

  static bool _webPermissionAsked = false;

  /// Asks for browser notification permission on a user gesture (tap/click)
  /// and registers the resulting FCM web token with the backend.
  static Future<void> requestWebPermission() async {
    if (!kIsWeb || !_initialized || _webPermissionAsked) return;
    _webPermissionAsked = true;
    try {
      final settings = await FirebaseMessaging.instance.requestPermission(
        alert: true,
        badge: true,
        sound: true,
      );
      if (settings.authorizationStatus == AuthorizationStatus.denied) {
        _webPermissionAsked = false;
        return;
      }
      final token = await getToken();
      if (token != null && token.isNotEmpty) {
        _tokenRefreshes.add(token);
      }
    } catch (_) {
      _webPermissionAsked = false;
    }
  }

  /// Forces FCM to discard the cached token and issue a new one.
  static Future<String?> refreshToken() async {
    if (isDesktopClient && !kIsWeb) return null;
    if (!_initialized) return null;
    try {
      await FirebaseMessaging.instance.deleteToken();
      if (kIsWeb) {
        final vapid = AppConfig.firebaseWebVapidKey;
        if (vapid.isEmpty) return null;
        return await FirebaseMessaging.instance.getToken(vapidKey: vapid);
      }
      return await FirebaseMessaging.instance.getToken();
    } catch (error) {
      debugPrint('FCM token refresh failed: $error');
      return null;
    }
  }

  static Future<String?> getToken() async {
    if (isDesktopClient && !kIsWeb) return null;
    if (!_initialized) return null;
    try {
      if (kIsWeb) {
        final vapid = AppConfig.firebaseWebVapidKey;
        if (vapid.isEmpty) return null;
        return await FirebaseMessaging.instance.getToken(vapidKey: vapid);
      }
      return await FirebaseMessaging.instance.getToken();
    } catch (error) {
      debugPrint('FCM token unavailable: $error');
      return null;
    }
  }

  static void _handleOpened(RemoteMessage message) {
    if ('${message.data['kind'] ?? ''}' == 'marketplace_order') {
      final orderId = int.tryParse('${message.data['order_id'] ?? ''}');
      if (orderId != null && orderId > 0) {
        orderToOpen.value = orderId;
      }
    }
    final raw = message.data['conversation_id'];
    final conversationId = int.tryParse('$raw');
    if (conversationId != null && conversationId > 0) {
      conversationToOpen.value = conversationId;
    }
  }
}
