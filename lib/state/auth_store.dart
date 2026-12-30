import 'dart:async';
import 'web_nav_memory.dart';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/widgets.dart';
import 'package:crypto/crypto.dart';
import 'package:geolocator/geolocator.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../core/api_client.dart';
import '../core/client_platform.dart';
import '../services/desktop_notifier.dart';
import '../services/notification_sound.dart';
import '../core/api_exception.dart';
import '../core/token_store.dart';
import '../core/ws_client.dart';
import '../services/local_media_cache.dart';
import '../services/location_service.dart';
import '../services/push_service.dart';
import 'chat_cache.dart';

class AuthStore extends ChangeNotifier {
  AuthStore(this.api, this.store, this.ws) {
    api.onUnauthorized = _refreshSession;
    _wsEventsSub = ws.events.listen(_onWsEvent);
    _pushForegroundSub = PushService.foregroundMessages.listen(
      (_) => _scheduleBadgeRefresh(),
    );
    _pushTokenSub = PushService.tokenRefreshes.listen(_savePushToken);
    _lifecycle = AppLifecycleListener(onStateChange: _onAppStateChanged);
    unawaited(_loadBackgroundLocation());
  }

  late final AppLifecycleListener _lifecycle;

  final ApiClient api;
  final TokenStore store;
  final WsClient ws;

  /// Accounts saved on this device (multi-user sign-in list).
  List<Map<String, dynamic>> savedSessions = <Map<String, dynamic>>[];
  String? _loginKey;
  int? _deviceId;

  Map<String, dynamic>? user;
  List<Map<String, dynamic>> accounts = <Map<String, dynamic>>[];

  /// Personal account owned by the signed-in user. Business chats are always
  /// started from the personal account, not the currently active account.
  int? get personalAccountId {
    for (final account in accounts) {
      if (account['type_code'] == 'personal' && account['account_id'] is int) {
        return account['account_id'] as int;
      }
    }
    return null;
  }

  int? activeAccountId;
  int unreadNotifications = 0;
  int unreadChatNotifications = 0;
  bool loading = true;
  String? lastError;

  String? _accessToken;
  String? _refreshToken;
  Future<bool>? _refreshFuture;
  DateTime? _lastRefreshAt;
  StreamSubscription? _wsEventsSub;
  StreamSubscription? _pushForegroundSub;
  StreamSubscription? _pushTokenSub;
  Timer? _badgeRefreshDebounce;
  Timer? _pushRetryTimer;
  int _pushRetryCount = 0;
  Timer? _realtimeTimer;
  bool _realtimeBusy = false;
  bool _locationConsent = false;

  bool get signedIn => _accessToken != null && user != null;

  bool get hasStoredToken => _accessToken != null && _accessToken!.isNotEmpty;

  bool get locationConsent => _locationConsent;

  void _onWsEvent(Map<String, dynamic> event) {
    final name = '${event['event']}';
    if (name == 'auth.revoked') {
      final payload = event['payload'];
      final other = payload is Map ? payload['device_id'] : null;
      final mine = _deviceId;
      if (mine != null && other != null && '$other' != '$mine') {
        lastError = 'Akun ini dipakai masuk di perangkat lain.';
        unawaited(_remoteSignOut());
      }
      return;
    }
    if (name != 'message.created' && name != 'notification.created') return;
    if (name == 'notification.created' && isNativeDesktop) {
      final payload = event['payload'];
      if (payload is Map) {
        final type = '${payload['type'] ?? ''}';
        final rawData = payload['data'];
        final data = rawData is Map
            ? Map<String, dynamic>.from(rawData)
            : <String, dynamic>{};
        final kind = '${data['kind'] ?? ''}';
        if (type.startsWith('order') ||
            type.contains('offer') ||
            kind.contains('order') ||
            kind.contains('offer')) {
          unawaited(NotificationSound.startOrderLoop());
          final orderId = data['order_id'] ?? data['job_id'];
          final parsedOrderId =
              orderId is int ? orderId : int.tryParse('${orderId ?? ''}');
          final id = '${payload['notification_id'] ?? orderId ?? DateTime.now().millisecondsSinceEpoch}';
          unawaited(showDesktopOrderNotification(
            id: 'order-$id',
            title: '${payload['title'] ?? 'Order baru'}',
            body: '${payload['body'] ?? ''}',
            orderId: parsedOrderId,
          ));
        }
      }
    }
    _scheduleBadgeRefresh();
  }

  Future<void> _remoteSignOut() async {
    await _clearSession();
    notifyListeners();
  }

  void _scheduleBadgeRefresh() {
    _badgeRefreshDebounce?.cancel();
    _badgeRefreshDebounce = Timer(const Duration(milliseconds: 700), () {
      refresh();
    });
  }

  Future<bool> registerPushToken() async {
    if (!signedIn) return false;
    final token = await PushService.getToken();
    if (token == null || token.isEmpty) return false;
    try {
      await api.post('me/push-token', {'push_token': token});
      _pushRetryCount = 0;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<bool> resetPushToken() async {
    if (!signedIn) return false;
    final token = await PushService.refreshToken();
    if (token == null || token.isEmpty) return false;
    try {
      await api.post('me/push-token', {'push_token': token});
      _pushRetryCount = 0;
      return true;
    } catch (_) {
      return false;
    }
  }

  Future<void> _registerPushToken() async {
    final registered = await registerPushToken();
    if (registered || !signedIn) return;
    // Firebase may not be ready on the first frame; retry briefly.
    _pushRetryTimer?.cancel();
    if (_pushRetryCount >= 5) return;
    _pushRetryCount++;
    _pushRetryTimer = Timer(const Duration(seconds: 10), () {
      _registerPushToken();
    });
  }

  Future<void> _savePushToken(String token) async {
    if (!signedIn || token.isEmpty) return;
    try {
      await api.post('me/push-token', {'push_token': token});
    } catch (_) {
      // Push registration is best-effort.
    }
  }

  /// Reconnects the realtime socket after the app returns to the foreground or
  /// the connection was dropped.
  Future<void> reconnectRealtime() async {
    if (_accessToken == null || _accessToken!.isEmpty) return;
    await ws.reconnect();
  }

  void clearChatBadge() {
    if (unreadChatNotifications == 0) return;
    unreadChatNotifications = 0;
    notifyListeners();
  }

  Future<void> markChatNotificationsRead({
    bool force = false,
    int? conversationId,
  }) async {
    if (!signedIn) return;
    if (conversationId == null) {
      if (unreadChatNotifications == 0 && !force) return;
      unreadChatNotifications = 0;
      notifyListeners();
    }
    try {
      await api.post('notifications/read-chat', {
        if (conversationId != null) 'conversation_id': conversationId,
      });
      if (conversationId != null) {
        await refresh();
      }
    } catch (_) {
      // Next refresh may restore the count; try again when leaving the tab.
    }
  }

  Map<String, dynamic>? get activeAccount {
    for (final account in accounts) {
      if (account['account_id'] == activeAccountId) return account;
    }
    return accounts.isEmpty ? null : accounts.first;
  }

  String get devicePlatform => clientPlatform;

  Future<void> bootstrap() async {
    loading = true;
    notifyListeners();
    try {
      await _loadSavedSessions();
      _accessToken = await store.readAccessToken();
      _refreshToken = await store.readRefreshToken();
      activeAccountId = store.activeAccountId;
      if (_accessToken != null && _accessToken!.isNotEmpty) {
        api.accessToken = _accessToken;
        api.activeAccountId = activeAccountId;
        await _loadMe();
        await _ensureLoginKey();
        await _upsertSavedSession();
        ws.connect(_accessToken!);
        _startRealtimeTracking();
        _registerPushToken();
      }
    } on ApiException catch (error) {
      if (error.statusCode == 401) {
        await _clearSession();
      } else {
        lastError =
            'Tidak dapat terhubung ke server. Periksa koneksi lalu coba lagi.';
      }
    } catch (_) {
      lastError =
          'Tidak dapat terhubung ke server. Periksa koneksi lalu coba lagi.';
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> retryBootstrap() async {
    lastError = null;
    await bootstrap();
  }

  Future<void> login(String email, String password, {String? totp}) async {
    loading = true;
    lastError = null;
    notifyListeners();
    try {
      final data = await api.post('auth/login', {
        'email': email.trim(),
        'password': password,
        if (totp != null && totp.trim().isNotEmpty) 'totp': totp.trim(),
        'device': await _devicePayload(),
      });
      await _applySession(data);
    } on ApiException catch (error) {
      lastError = error.message;
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Creates a short-lived QR session for signing in on the web.
  Future<Map<String, dynamic>> startQrLogin() async {
    return api.post('auth/qr/start', {'device': await _devicePayload()});
  }

  /// Polls a QR login session; applies the session once the phone approves.
  Future<Map<String, dynamic>> pollQrLogin(
    String qrId,
    String claimToken,
  ) async {
    final data = await api.post('auth/qr/poll', {
      'qr_id': qrId,
      'claim_token': claimToken,
    });
    if ('${data['status'] ?? ''}' == 'approved' &&
        '${data['access_token'] ?? ''}'.isNotEmpty) {
      loading = true;
      notifyListeners();
      try {
        await _applySession(data);
      } finally {
        loading = false;
        notifyListeners();
      }
    }
    return data;
  }

  /// Approves a QR login from an already signed-in phone.
  Future<void> approveQrLogin(String qrId, String token) async {
    await api.post('auth/qr/approve', {
      'qr_id': qrId,
      'token': token,
      if (activeAccountId != null) 'account_id': activeAccountId,
    });
  }

  /// Rejects a QR login request from the phone.
  Future<void> denyQrLogin(String qrId, String token) async {
    await api.post('auth/qr/deny', {'qr_id': qrId, 'token': token});
  }

  Future<void> register({
    required String email,
    required String password,
    required String passwordConfirmation,
    required String displayName,
    required String username,
    String referralCode = '',
  }) async {
    loading = true;
    lastError = null;
    notifyListeners();
    try {
      final data = await api.post('auth/register', {
        'email': email.trim(),
        'password': password,
        'password_confirmation': passwordConfirmation,
        'display_name': displayName.trim(),
        'username': username.trim().toLowerCase(),
        if (referralCode.trim().isNotEmpty) 'referral_code': referralCode.trim(),
        'device': await _devicePayload(),
      });
      await _applySession(data);
    } on ApiException catch (error) {
      lastError = error.message;
      rethrow;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  /// Sends a fresh verification link to the signed-in user's email.
  Future<void> resendVerification() async {
    await api.post('auth/email/resend', {});
  }

  /// Sends a password reset link to [email] (works while signed out).
  Future<void> forgotPassword(String email) async {
    await api.post('auth/password/forgot', {'email': email.trim()});
  }

  /// Changes the signed-in user's password after checking the current one.
  Future<void> changePassword({
    required String currentPassword,
    required String newPassword,
  }) async {
    await api.patch('me', {
      'current_password': currentPassword,
      'password': newPassword,
    });
  }

  Future<void> refresh() async {
    if (!signedIn) return;
    try {
      await _loadMe();
      notifyListeners();
    } on ApiException {
      // Keep the last known state; the next authorized call may refresh.
    }
  }

  Future<void> switchAccount(int accountId) async {
    await api.post('accounts/$accountId/activate');
    activeAccountId = accountId;
    api.activeAccountId = accountId;
    await store.saveActiveAccount(accountId);
    notifyListeners();
  }

  /// "Keluar" only leaves the account on this device; it stays in the
  /// sign-in list so it can be entered again without a password.
  Future<void> logout() async {
    try {
      await api.delete('me/push-token');
    } catch (_) {}
    try {
      await api.post('auth/logout');
    } catch (_) {}
    await _clearSession();
    notifyListeners();
  }

  /// Permanently deletes the signed-in account, then clears the local session.
  Future<void> deleteAccount({
    required String password,
    required String email,
  }) async {
    await api.post('me/delete', {
      'password': password,
      'email': email,
    });
    await _clearSession();
    notifyListeners();
  }

  /// Local 6-digit PIN, hashed on this device only (never sent to the server).
  /// One PIN per user per device.
  static const _pinRounds = 30000;
  bool pinSet = false;

  Future<bool> _loadPinFor(int userId) async {
    try {
      var stored = await store.readPinHash(userId);
      if (stored == null || stored.isEmpty) {
        // Migrate the old device-wide PIN to the first user that signs in.
        final legacy = await store.readLegacyPinHash();
        if (legacy != null && legacy.isNotEmpty) {
          await store.savePinHash(userId, legacy);
          await store.deleteLegacyPinHash();
          stored = legacy;
        }
      }
      return stored != null && stored.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  String _hashPin(String pin, String salt) {
    List<int> bytes = utf8.encode('$salt|$pin');
    for (var i = 0; i < _pinRounds; i++) {
      bytes = sha256.convert(bytes).bytes;
    }
    return base64Url.encode(bytes);
  }

  int? get _currentUserId {
    final id = user?['user_id'];
    return id is int ? id : int.tryParse('${id ?? ''}');
  }

  Future<bool> setPin(String pin) async {
    final userId = _currentUserId;
    if (userId == null) return false;
    try {
      final random = math.Random.secure();
      final saltBytes = List<int>.generate(16, (_) => random.nextInt(256));
      final salt = base64Url.encode(saltBytes);
      await store.savePinHash(userId, '$salt:${_hashPin(pin, salt)}');
      pinSet = true;
      notifyListeners();
      return true;
    } catch (_) {
      lastError = 'Gagal menyimpan PIN di perangkat ini.';
      return false;
    }
  }

  /// True when this user already has a PIN on this device.
  Future<bool> hasPinFor(int userId) async {
    try {
      final stored = await store.readPinHash(userId);
      return stored != null && stored.isNotEmpty;
    } catch (_) {
      return false;
    }
  }

  Future<bool> verifyPinFor(int userId, String pin) async {
    try {
      final stored = await store.readPinHash(userId);
      if (stored == null || !stored.contains(':')) return false;
      final salt = stored.substring(0, stored.indexOf(':'));
      return stored == '$salt:${_hashPin(pin, salt)}';
    } catch (_) {
      return false;
    }
  }

  /// Saved-account sign-in (PIN is verified locally by the caller).
  Future<bool> switchTo(int userId) async {
    final entry = savedSessions.firstWhere(
      (item) => '${item['user_id']}' == '$userId',
      orElse: () => <String, dynamic>{},
    );
    final key = '${entry['login_key'] ?? ''}';
    if (key.isEmpty) {
      lastError = 'Akun ini perlu masuk dengan password sekali lagi.';
      notifyListeners();
      return false;
    }
    lastError = null;
    notifyListeners();
    try {
      final data = await api.post('auth/switch', {
        'login_key': key,
        'device': await _devicePayload(),
      });
      // Do not carry the previous user's cached chats/media across accounts.
      ChatCache.clearAll();
      ChatDrafts.clearAll();
      await LocalMediaCache.clear();
      _loginKey = key;
      await _applySession(
        Map<String, dynamic>.from(data as Map),
        keepLoginKey: key,
      );
      return true;
    } on ApiException catch (error) {
      lastError = error.message;
      if (error.statusCode == 401) {
        await forgetSession(userId, notifyServer: false);
      }
      return false;
    } catch (_) {
      lastError = 'Tidak dapat terhubung ke server.';
      return false;
    } finally {
      loading = false;
      notifyListeners();
    }
  }

  Future<void> forgetSession(int userId, {bool notifyServer = true}) async {
    final entry = savedSessions.firstWhere(
      (item) => '${item['user_id']}' == '$userId',
      orElse: () => <String, dynamic>{},
    );
    savedSessions.removeWhere((item) => '${item['user_id']}' == '$userId');
    await _saveSavedSessions();
    final key = '${entry['login_key'] ?? ''}';
    if (notifyServer && key.isNotEmpty) {
      try {
        await api.post('auth/forget-device', {'login_key': key});
      } catch (_) {}
    }
    notifyListeners();
  }

  Future<void> _applySession(
    Map<String, dynamic> data, {
    String? keepLoginKey,
  }) async {
    _loginKey = '${data['login_key'] ?? keepLoginKey ?? _loginKey ?? ''}';
    if (_loginKey!.isEmpty) _loginKey = null;
    final deviceId = data['device_id'];
    _deviceId = deviceId is int ? deviceId : int.tryParse('$deviceId');
    _accessToken = '${data['access_token'] ?? ''}';
    _refreshToken = '${data['refresh_token'] ?? ''}';
    api.accessToken = _accessToken;
    activeAccountId = data['active_account_id'] is int
        ? data['active_account_id'] as int
        : int.tryParse('${data['active_account_id']}');
    api.activeAccountId = activeAccountId;
    user = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : null;
    accounts = _accountList(data['accounts']);
    unreadNotifications = 0;
    await store.saveTokens(
      accessToken: _accessToken ?? '',
      refreshToken: _refreshToken,
    );
    await store.saveActiveAccount(activeAccountId);
    _lastRefreshAt = DateTime.now();
    ws.connect(_accessToken ?? '');
    await _loadMe();
    await _ensureLoginKey();
    await _upsertSavedSession();
    _startRealtimeTracking();
    await _registerPushToken();
  }

  /// Older installs have a session but no saved-account key yet; fetch one so
  /// the account appears in the sign-in list immediately after upgrading.
  Future<void> _ensureLoginKey() async {
    if (_loginKey != null && _loginKey!.isNotEmpty) return;
    if (_accessToken == null || _accessToken!.isEmpty) return;
    try {
      final data = await api.post('auth/login-key', const {});
      final key = '${(data as Map)['login_key'] ?? ''}';
      if (key.isNotEmpty) _loginKey = key;
    } catch (_) {}
  }

  Future<void> _loadSavedSessions() async {
    final raw = await store.readSavedSessions();
    if (raw == null || raw.isEmpty) return;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        savedSessions = decoded
            .whereType<Map>()
            .map((item) => Map<String, dynamic>.from(item))
            .toList();
      }
    } catch (_) {}
  }

  Future<void> _saveSavedSessions() async {
    try {
      await store.writeSavedSessions(jsonEncode(savedSessions));
    } catch (_) {}
  }

  Future<void> _upsertSavedSession() async {
    final current = user;
    if (current == null) return;
    final personal = accounts.firstWhere(
      (account) => account['type_code'] == 'personal',
      orElse: () => accounts.isNotEmpty ? accounts.first : <String, dynamic>{},
    );
    savedSessions.removeWhere(
      (item) => '${item['user_id']}' == '${current['user_id']}',
    );
    savedSessions.insert(0, {
      'user_id': current['user_id'],
      'email': current['email'],
      'display_name': current['display_name'],
      'handle': personal['handle'],
      'avatar_media_id': personal['avatar_media_id'],
      'login_key': _loginKey,
      'device_id': _deviceId,
      'active_account_id': activeAccountId,
      'updated_at': DateTime.now().toIso8601String(),
    });
    await _saveSavedSessions();
  }

  Future<void> _loadMe() async {
    final data = await api.get('me');
    if (data is! Map) return;
    user = data['user'] is Map
        ? Map<String, dynamic>.from(data['user'] as Map)
        : user;
    accounts = _accountList(data['accounts']);
    final active = data['active_account_id'];
    activeAccountId = active is int ? active : int.tryParse('$active');
    api.activeAccountId = activeAccountId;
    unreadNotifications = data['unread_notifications'] is int
        ? data['unread_notifications'] as int
        : 0;
    unreadChatNotifications = data['unread_chat_notifications'] is int
        ? data['unread_chat_notifications'] as int
        : 0;
    final uid = user?['user_id'];
    pinSet = uid is int ? await _loadPinFor(uid) : false;
    final consents = data['consents'];
    _locationConsent = consents is Map &&
        consents['location'] is Map &&
        consents['location']['granted'] == true;
    await store.saveActiveAccount(activeAccountId);
    if (_locationConsent) {
      _syncRealtimeLocations();
    }
  }

  @override
  void dispose() {
    unawaited(_stopBackgroundStream());
    _lifecycle.dispose();
    _wsEventsSub?.cancel();
    _pushForegroundSub?.cancel();
    _pushTokenSub?.cancel();
    _badgeRefreshDebounce?.cancel();
    _pushRetryTimer?.cancel();
    _realtimeTimer?.cancel();
    super.dispose();
  }

  void _startRealtimeTracking() {
    _realtimeTimer ??= Timer.periodic(
      const Duration(seconds: 60),
      (_) => _syncRealtimeLocations(),
    );
  }

  /// Last position actually sent, per account, to avoid redundant requests.
  final Map<int, _SentLocation> _sentLocations = {};
  DateTime _lastLocationSync = DateTime.fromMillisecondsSinceEpoch(0);
  bool _appInBackground = false;

  static const _backgroundLocationKey = 'sekitar_background_location';

  /// Opt-in: keep sending the position every 5 minutes while the app is in the
  /// background (foreground service on Android).
  bool backgroundLocation = false;
  StreamSubscription<Position>? _backgroundSub;
  DateTime _lastBackgroundPush = DateTime.fromMillisecondsSinceEpoch(0);

  Future<void> _loadBackgroundLocation() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      backgroundLocation = prefs.getBool(_backgroundLocationKey) ?? false;
      if (backgroundLocation && _appInBackground && signedIn) {
        _startBackgroundStream();
      }
      if (backgroundLocation) notifyListeners();
    } catch (_) {
      // Defaults to off.
    }
  }

  /// Enables or disables background updates, asking for the "always" location
  /// permission (and the battery optimisation exemption on Android).
  Future<bool> setBackgroundLocation(bool enabled) async {
    if (isDesktopClient) return false;
    if (enabled) {
      var status = await Permission.locationAlways.status;
      if (!status.isGranted) {
        if (!(await Permission.location.status).isGranted) {
          await Permission.location.request();
        }
        status = await Permission.locationAlways.request();
        if (!status.isGranted) return false;
      }
      if (Platform.isAndroid) {
        final battery = await Permission.ignoreBatteryOptimizations.status;
        if (!battery.isGranted) {
          await Permission.ignoreBatteryOptimizations.request();
        }
      }
    }
    backgroundLocation = enabled;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_backgroundLocationKey, enabled);
    } catch (_) {}
    if (enabled) {
      if (_appInBackground) _startBackgroundStream();
    } else {
      await _stopBackgroundStream();
      // Realtime GPS off means no group location stays shared.
      if (signedIn) {
        try {
          await api.delete('me/live-locations');
        } catch (_) {
          // Best effort: the server also expires stale shares.
        }
        // Realtime-GPS businesses go offline with the switch; frozen pins stay.
        for (final account in List<Map<String, dynamic>>.from(accounts)) {
          if ('${account['type_code']}' == 'personal' ||
              '${account['location_mode']}' == 'fixed' ||
              account['is_active'] == false) {
            continue;
          }
          final id = account['account_id'];
          if (id is! int) continue;
          try {
            await api.patch('accounts/$id', {'is_active': false});
          } catch (_) {
            // Best effort; the account list refreshes below.
          }
        }
        await refresh();
      }
    }
    notifyListeners();
    return true;
  }

  void _onAppStateChanged(AppLifecycleState state) {
    // `inactive` also fires for the notification shade or an incoming call;
    // only a real background transition should start the location service.
    final background = state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached;
    _appInBackground = background;
    if (background) {
      if (backgroundLocation) _startBackgroundStream();
    } else {
      unawaited(_stopBackgroundStream());
    }
  }

  void _startBackgroundStream() {
    if (isDesktopClient) return;
    if (!signedIn || !_locationConsent || _backgroundSub != null) return;
    final LocationSettings settings = Platform.isAndroid
        ? AndroidSettings(
            accuracy: LocationAccuracy.medium,
            intervalDuration: const Duration(minutes: 5),
            distanceFilter: 0,
            foregroundNotificationConfig: const ForegroundNotificationConfig(
              notificationTitle: 'ByDerr Beta',
              notificationText: 'Memperbarui lokasi tiap 5 menit',
              notificationChannelName: 'Lokasi ByDerr Beta',
              enableWakeLock: true,
              setOngoing: true,
            ),
          )
        : AppleSettings(
            accuracy: LocationAccuracy.medium,
            activityType: ActivityType.other,
            allowBackgroundLocationUpdates: true,
            showBackgroundLocationIndicator: true,
            pauseLocationUpdatesAutomatically: false,
          );
    _backgroundSub =
        Geolocator.getPositionStream(locationSettings: settings).listen(
      (position) {
        // The OS may deliver more often than the requested interval.
        if (DateTime.now().difference(_lastBackgroundPush) <
            const Duration(seconds: 290)) {
          return;
        }
        _lastBackgroundPush = DateTime.now();
        final reading = LocationSample(
          latitude: position.latitude,
          longitude: position.longitude,
          mocked: position.isMocked,
          accuracyM:
              position.accuracy.isFinite ? position.accuracy.round() : null,
          speedMps: position.speed.isFinite ? position.speed : null,
          heading: position.heading.isFinite ? position.heading.round() : null,
        );
        unawaited(_pushReading(reading, force: true));
      },
      onError: (_) {},
      cancelOnError: false,
    );
  }

  Future<void> _stopBackgroundStream() async {
    await _backgroundSub?.cancel();
    _backgroundSub = null;
  }

  Future<void> _syncRealtimeLocations() async {
    if (!signedIn || !_locationConsent || _realtimeBusy) return;
    // Presence must stay fresh (online window is ~2 min), but there is no
    // reason to read GPS and hit the API more often than once a minute.
    final minInterval = _appInBackground
        ? const Duration(seconds: 90)
        : const Duration(seconds: 60);
    if (DateTime.now().difference(_lastLocationSync) < minInterval) return;
    final reading = await LocationService.sample();
    if (reading == null) return;
    await _pushReading(reading);
  }

  /// Sends one reading to every account that follows the device position.
  Future<void> _pushReading(LocationSample reading,
      {bool force = false}) async {
    if (!signedIn || !_locationConsent) {
      if (_backgroundSub != null) await _stopBackgroundStream();
      return;
    }
    if (_realtimeBusy) return;
    final targets = accounts.where((account) {
      final allowsPresence = account['allows_presence'] == true;
      if (allowsPresence) return account['location_mode'] == 'realtime';
      // Personal accounts follow the phone so nearby posts can find them.
      // Business pins stay where the owner placed them.
      return account['type_code'] == 'personal';
    }).toList();
    if (targets.isEmpty) return;
    _realtimeBusy = true;
    try {
      for (final account in targets) {
        final accountId = account['account_id'];
        if (accountId == null) continue;
        final previous = _sentLocations[accountId];
        if (!force &&
            previous != null &&
            previous.movedLessThan(reading.latitude, reading.longitude, 15) &&
            DateTime.now().difference(previous.at) <
                const Duration(seconds: 60)) {
          // Standing still: keep the heartbeat but skip the extra request.
          continue;
        }
        final allowsPresence = account['allows_presence'] == true;
        final path = allowsPresence
            ? 'accounts/$accountId/presence'
            : 'accounts/$accountId/location';
        try {
          await api.put(path, {
            'lat': reading.latitude,
            'lng': reading.longitude,
            'mock_location': reading.mocked,
            if (reading.accuracyM != null) 'accuracy_m': reading.accuracyM,
            if (reading.speedMps != null) 'speed_mps': reading.speedMps,
            if (reading.heading != null) 'heading': reading.heading,
            if (!allowsPresence) 'source': 'gps',
          });
          _sentLocations[accountId] = _SentLocation(
              reading.latitude, reading.longitude, DateTime.now());
        } catch (_) {
          // One account failing should not stop the others.
        }
      }
      _lastLocationSync = DateTime.now();
    } finally {
      _realtimeBusy = false;
    }
  }

  Future<bool> _refreshSession() {
    // If the access token was just renewed (login/refresh), a 401 is almost
    // always a request that was built with the previous header (cached image
    // requests, parallel calls). Retry it once with the current token instead
    // of rotating again; repeatedly refreshing on those 401s used to burn
    // refresh tokens and could end the session.
    final refreshedAt = _lastRefreshAt;
    if (refreshedAt != null &&
        DateTime.now().difference(refreshedAt) < const Duration(seconds: 15)) {
      return Future.value(true);
    }
    // Concurrent 401s share one refresh so the server sees a single request.
    final inFlight = _refreshFuture;
    if (inFlight != null) return inFlight;
    final future = _performRefresh();
    _refreshFuture = future;
    future.whenComplete(() {
      if (identical(_refreshFuture, future)) _refreshFuture = null;
    });
    return future;
  }

  Future<bool> _performRefresh() async {
    final refreshToken = _refreshToken ?? await store.readRefreshToken();
    if (refreshToken == null || refreshToken.isEmpty) return false;
    try {
      final data = await api.post('auth/refresh', {
        'refresh_token': refreshToken,
        'device_uuid': store.deviceUuid,
      });
      _accessToken = '${data['access_token'] ?? ''}';
      _refreshToken = '${data['refresh_token'] ?? refreshToken}';
      api.accessToken = _accessToken;
      final active = data['active_account_id'];
      if (active != null) {
        activeAccountId = active is int ? active : int.tryParse('$active');
        api.activeAccountId = activeAccountId;
      }
      await store.saveTokens(
        accessToken: _accessToken ?? '',
        refreshToken: _refreshToken,
      );
      _lastRefreshAt = DateTime.now();
      return _accessToken != null && _accessToken!.isNotEmpty;
    } on ApiException catch (error) {
      // Only a rejected refresh token ends the session. Network errors,
      // timeouts, rate limits, and server errors keep the stored session so a
      // later attempt can recover without logging the user out.
      if (error.statusCode == 401 || error.statusCode == 422) {
        await _clearSession();
        notifyListeners();
      }
      return false;
    } catch (_) {
      return false;
    }
  }

  Future<void> _clearSession() async {
    final clearedUserId = user?['user_id'];
    await WebNavMemory.clearForUser(clearedUserId);
    ChatCache.clearAll();
    ChatDrafts.clearAll();
    await LocalMediaCache.clear();
    _accessToken = null;
    _refreshToken = null;
    _loginKey = null;
    _deviceId = null;
    api.accessToken = null;
    api.activeAccountId = null;
    user = null;
    accounts = [];
    activeAccountId = null;
    unreadNotifications = 0;
    unreadChatNotifications = 0;
    _locationConsent = false;
    pinSet = false;
    _realtimeTimer?.cancel();
    _realtimeTimer = null;
    await _stopBackgroundStream();
    await store.clear();
    await ws.disconnect();
  }

  Future<Map<String, dynamic>> _devicePayload() async {
    String version = '';
    try {
      version = (await PackageInfo.fromPlatform()).version;
    } catch (_) {
      // Keep an empty version when package info is unavailable.
    }
    return {
      'device_uuid': store.deviceUuid,
      'platform': devicePlatform,
      'app_version': version,
    };
  }

  List<Map<String, dynamic>> _accountList(dynamic raw) {
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }
}

/// Last position sent for one account, used to skip redundant requests.
class _SentLocation {
  const _SentLocation(this.lat, this.lng, this.at);

  final double lat;
  final double lng;
  final DateTime at;

  bool movedLessThan(double otherLat, double otherLng, double meters) {
    final dLat = (otherLat - lat) * 111320;
    final dLng = (otherLng - lng) *
        111320 *
        math.cos(lat * math.pi / 180);
    return (dLat * dLat + dLng * dLng) < meters * meters;
  }
}
