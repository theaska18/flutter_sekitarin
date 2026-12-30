import 'dart:async';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_callkit_incoming/entities/entities.dart';
import 'package:flutter_callkit_incoming/flutter_callkit_incoming.dart';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

import '../config.dart';
import '../core/client_platform.dart';
import '../state/auth_store.dart';
import '../l10n/ui_text.dart';
import '../ui/calls/incoming_call_screen.dart';
import '../ui/calls/webrtc_call_screen.dart';
import 'call_notifier.dart';
import 'call_session.dart';
import 'pip_service.dart';
import 'push_service.dart';

/// Voice/video calls: direct calls ring through CallKit, group calls are only
/// advertised inside their conversation.
class CallService extends ChangeNotifier with WidgetsBindingObserver {
  CallService._();

  static final CallService instance = CallService._();

  AuthStore? _auth;
  bool _attached = false;
  final List<StreamSubscription<dynamic>> _subscriptions = [];

  Map<String, dynamic>? _incoming;
  Map<String, dynamic>? _outgoing;
  Map<String, dynamic>? _active;
  final Map<int, Map<String, dynamic>> _groupCalls = {};
  Map<String, dynamic>? _pendingAccept;
  bool _joining = false;
  final Set<int> _acceptedCalls = {};
  final Set<int> _programmaticCallKitEnds = {};
  final Set<int> _mediaReadyCalls = {};
  int? _activeMeetCallId;
  bool _callScreenVisible = false;
  int? _callScreenCallId;
  int _screenRetries = 0;
  Timer? _heartbeat;
  bool _clearedStaleCallkit = false;
  bool _incomingRouteOpen = false;
  bool _foreground = true;
  final Set<int> _seenIncoming = {};

  /// Navigation handle so calls can be opened from background events.
  static final GlobalKey<NavigatorState> navigatorKey =
      GlobalKey<NavigatorState>();
  static final GlobalKey<ScaffoldMessengerState> messengerKey =
      GlobalKey<ScaffoldMessengerState>();

  /// Signals the open call screen that the remote side ended the call.
  final ValueNotifier<int?> endSignal = ValueNotifier(null);

  void markCallMediaReady(int? callId) {
    if (callId != null) _mediaReadyCalls.add(callId);
  }

  /// Called by [CallSession] when the call ends (local hang-up, remote end or
  /// the mini window's red button). Cleans the backend call and local state.
  Future<void> endCallFromSession(int? callId) async {
    _heartbeat?.cancel();
    _heartbeat = null;
    if (_activeMeetCallId == callId) _activeMeetCallId = null;
    final groupConversationId = _groupConversationForCall(callId);
    if (callId != null) {
      _mediaReadyCalls.remove(callId);
      _acceptedCalls.remove(callId);
      try {
        await FlutterCallkitIncoming.endCall('call-$callId');
      } catch (_) {}
      try {
        await _auth?.api.post('calls/$callId/end');
      } catch (_) {}
      if (groupConversationId != null) {
        try {
          await _auth?.api.post('calls/$callId/leave');
        } catch (_) {}
        await _refreshGroupCall(groupConversationId);
      }
    }
    if (_active != null && _asInt(_active!['call_id']) == callId) {
      _active = null;
    }
    if (_outgoing != null && _asInt(_outgoing!['call_id']) == callId) {
      _outgoing = null;
    }
    notifyListeners();
  }

  int? _groupConversationForCall(int? callId) {
    if (callId == null) return null;
    for (final entry in _groupCalls.entries) {
      if (_asInt(entry.value['call_id']) == callId) return entry.key;
    }
    return null;
  }

  /// Refresh one group call marker from the server and drop it when ended.
  Future<void> refreshGroupCall(int conversationId) =>
      _refreshGroupCall(conversationId);

  Future<void> _refreshGroupCall(int conversationId) async {
    final auth = _auth;
    if (auth == null) return;
    try {
      final data = await auth.api.get('conversations/$conversationId/call');
      final active = data is Map && data['active_call'] is Map
          ? Map<String, dynamic>.from(data['active_call'] as Map)
          : null;
      if (active != null) {
        _groupCalls[conversationId] = active;
      } else {
        _groupCalls.remove(conversationId);
      }
      notifyListeners();
    } catch (_) {}
  }

  void markCallScreenVisible(int? callId) {
    _callScreenVisible = true;
    _callScreenCallId = callId;
    _screenRetries = 0;
  }

  void markCallScreenClosed(int? callId) {
    if (callId != null && _callScreenCallId != callId) return;
    _callScreenVisible = false;
    _callScreenCallId = null;
  }

  String? get accessToken => _auth?.api.accessToken;

  /// Display name of the other participant for a direct call, from the call
  /// payload (the Jitsi presence nick is not always available yet).
  String _peerDisplayName(int? callId) {
    for (final source in [_active, _outgoing, _incoming]) {
      if (source == null) continue;
      if (callId != null && _asInt(source['call_id']) != callId) continue;
      final peer = source['peer'];
      if (peer is Map) {
        final name = '${peer['display_name'] ?? ''}'.trim();
        if (name.isNotEmpty) return name;
      }
      final caller = source['caller'];
      if (caller is Map) {
        final name = '${caller['display_name'] ?? ''}'.trim();
        if (name.isNotEmpty) return name;
      }
    }
    return '';
  }

  Map<String, dynamic>? _peerAccount(int? callId) {
    for (final source in [_active, _outgoing, _incoming]) {
      if (source == null) continue;
      if (callId != null && _asInt(source['call_id']) != callId) continue;
      if (source['peer'] is Map) {
        return Map<String, dynamic>.from(source['peer'] as Map);
      }
    }
    return null;
  }

  Map<String, dynamic>? get incomingCall => _incoming;
  Map<String, dynamic>? get outgoingCall => _outgoing;
  Map<String, dynamic>? get activeCall => _active;

  Map<String, dynamic>? groupCall(int conversationId) =>
      _groupCalls[conversationId];

  bool get ringing => _incoming != null || _outgoing != null;

  /// True once the callee device reported the incoming call (show "Berdering"
  /// instead of "Memanggil").
  bool outgoingRinging = false;
  CallKitParams? _outgoingParams;

  void attach(AuthStore auth) {
    if (_attached && identical(_auth, auth)) return;
    _auth = auth;
    if (_attached) return;
    _attached = true;
    WidgetsBinding.instance.addObserver(this);
    _subscriptions.add(auth.ws.events.listen(_onWsEvent));
    _subscriptions.add(PushService.foregroundMessages.listen(_onPushMessage));
    if (!isDesktopClient) {
      _subscriptions
          .add(FlutterCallkitIncoming.onEvent.listen(_onCallKitEvent));
      _prepareCallKit();
    } else if (kIsWeb) {
      _handleWebCallAction();
    }
    if (_pendingAccept != null) {
      final pending = _pendingAccept!;
      _pendingAccept = null;
      _acceptIncoming(pending);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    _foreground = state == AppLifecycleState.resumed;
    if (state == AppLifecycleState.resumed) {
      // Drop any CallKit UI left behind by a declined/cancelled call.
      if (!isDesktopClient && _incoming == null && _active == null && _outgoing == null) {
        unawaited(() async {
          try {
            await FlutterCallkitIncoming.endAllCalls();
          } catch (_) {}
        }());
      }
      // The accept may have arrived while the process was starting (CallKit
      // cold start) or the call screen may have been lost while resuming.
      unawaited(_resumeAcceptedCall());
      // If the remote side ended an outgoing call while the app was in the
      // background, close it immediately on resume instead of waiting for the
      // ringing screen poll.
      final pendingOutgoing = _asInt(_outgoing?['call_id']);
      if (pendingOutgoing != null) {
        unawaited(refreshCall(pendingOutgoing));
      }
      Future.delayed(const Duration(seconds: 3), _retryAnsweredCallScreen);
    }
  }

  /// Ensures an answered call that never reached its call screen (media not
  /// ready) is opened once the app is back in the foreground.
  Future<void> _retryAnsweredCallScreen() async {
    if (!_appResumed || _joining || _callScreenVisible) return;
    final active = _active;
    final callId = _asInt(active?['call_id']);
    if (callId == null) return;
    if (_mediaReadyCalls.contains(callId)) return;
    if (_screenRetries >= 2) return;
    final auth = _auth;
    if (auth == null || !auth.signedIn) return;
    try {
      final data = await auth.api.get('calls/$callId');
      final call = data['call'] is Map
          ? Map<String, dynamic>.from(data['call'] as Map)
          : null;
      final jitsi = data['jitsi'] is Map
          ? Map<String, dynamic>.from(data['jitsi'] as Map)
          : null;
      if (call == null || jitsi == null) return;
      final status = '${call['status']}';
      if (status != 'answered' && status != 'active') return;
      _screenRetries++;
      unawaited(() async {
        try {
          await _auth?.api.post(
            'me/call-debug',
            {
              'stage': 'retry-call-screen',
              'room': '${jitsi['room'] ?? ''}',
              'payload': 'call=$callId status=$status',
            },
          );
        } catch (_) {}
      }());
      await joinJitsi(
        jitsi,
        kind: '${call['kind'] ?? active?['kind'] ?? 'voice'}',
        callId: callId,
      );
    } catch (_) {}
  }

  Future<void> _prepareCallKit() async {
    if (isDesktopClient) return;
    try {
      await FlutterCallkitIncoming.requestNotificationPermission({
        'title': 'Izin notifikasi',
        'rationaleMessagePermission':
            'Notifikasi dibutuhkan untuk menampilkan panggilan masuk.',
        'postNotificationMessageRequired':
            'Izinkan notifikasi agar panggilan masuk terlihat.',
      });
      final allowed = await FlutterCallkitIncoming.canUseFullScreenIntent();
      if (!allowed) {
        await FlutterCallkitIncoming.requestFullIntentPermission();
      }
      await _resumeAcceptedCall();
      await _clearStaleCallkit();
    } catch (error) {
      debugPrint('CallKit setup failed: $error');
    }
  }

  /// Dismiss call UI left behind by a previous crashed/killed call.
  Future<void> _clearStaleCallkit() async {
    if (isDesktopClient) return;
    if (_clearedStaleCallkit) return;
    _clearedStaleCallkit = true;
    if (_incoming != null || _active != null || _outgoing != null || _joining) {
      return;
    }
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      if (calls.any((call) => call.isAccepted == true)) return;
      await FlutterCallkitIncoming.endAllCalls();
    } catch (_) {}
  }

  /// The app may have been killed when the user accepted a call. Resume it.
  Future<void> _resumeAcceptedCall() async {
    if (isDesktopClient) return;
    try {
      final calls = await FlutterCallkitIncoming.activeCalls();
      for (final call in calls) {
        if (call.isAccepted != true) continue;
        final extra = Map<String, dynamic>.from(call.extra ?? {});
        if ('${extra['outgoing']}' == '1') continue;
        final callId = _asInt(extra['call_id']);
        if (callId == null) continue;
        _acceptIncoming(extra);
        return;
      }
    } catch (_) {}
  }

  void syncConversations(List<Map<String, dynamic>> items) {
    var changed = false;
    for (final item in items) {
      if (item['type'] != 'group') continue;
      final conversationId = item['conversation_id'];
      if (conversationId is! int) continue;
      final active = item['active_call'];
      if (active is Map) {
        final next = Map<String, dynamic>.from(active);
        if (!mapEquals(_groupCalls[conversationId], next)) {
          _groupCalls[conversationId] = next;
          changed = true;
        }
      } else if (_groupCalls.remove(conversationId) != null) {
        changed = true;
      }
    }
    if (changed) notifyListeners();
  }

  void setGroupCallFromConversation(Map<String, dynamic> conversation) {
    if (conversation['type'] != 'group') return;
    final conversationId = conversation['conversation_id'];
    if (conversationId is! int) return;
    final active = conversation['active_call'];
    if (active is Map) {
      _groupCalls[conversationId] = Map<String, dynamic>.from(active);
    } else {
      _groupCalls.remove(conversationId);
    }
    // initState calls this while the tree is building; defer the notification
    // so listeners (e.g. ChatListScreen) do not setState during build.
    Future.microtask(notifyListeners);
  }

  void _onWsEvent(Map<String, dynamic> event) {
    final name = '${event['event']}';
    final payload = event['payload'];
    if (payload is! Map) return;
    final data = Map<String, dynamic>.from(payload);
    switch (name) {
      case 'call.incoming':
        _presentIncoming(data);
      case 'call.ringing':
        final ringingId = _asInt(data['call_id']);
        final mine = _asInt((_outgoing ?? _active)?['call_id']);
        if (ringingId != null && mine == ringingId && !outgoingRinging) {
          outgoingRinging = true;
          _updateOutgoingNotification();
          notifyListeners();
        }
      case 'call.answered':
        final answeredId = _asInt(data['call_id']);
        final wasOutgoing = _outgoing != null &&
            answeredId != null &&
            _asInt(_outgoing?['call_id']) == answeredId;
        _outgoing = data;
        _active = data;
        _incoming = null;
        // From this point the CallKit notification teardown must not be
        // treated as a user hang-up; the in-app media takes over.
        if (answeredId != null) {
          _acceptedCalls.add(answeredId);
          if (wasOutgoing && !isDesktopClient) {
            unawaited(FlutterCallkitIncoming.setCallConnected('call-$answeredId')
                .catchError((_) {}));
          }
        }
        notifyListeners();
      case 'call.ended':
      case 'call.canceled':
        _handleRemoteEnd(data);
      case 'call.started':
      case 'call.updated':
        final conversationId = data['conversation_id'];
        if (conversationId is int) {
          if ('${data['status'] ?? 'active'}' == 'active') {
            _groupCalls[conversationId] = data;
          } else {
            _groupCalls.remove(conversationId);
          }
          notifyListeners();
        }
    }
  }

  void _handleRemoteEnd(Map<String, dynamic> data) {
    final callId = _asInt(data['call_id']);
    final wasIncoming =
        callId != null && _incoming?['call_id'] == callId;
    final wasOutgoing =
        callId != null && _outgoing?['call_id'] == callId;
    final wasActive = callId != null && _active?['call_id'] == callId;
    if (wasIncoming) {
      _incoming = null;
      unawaited(closeCallNotification('call-$callId'));
    }
    if (wasOutgoing) _outgoing = null;
    if (wasActive) _active = null;
    if (wasIncoming || wasOutgoing || wasActive) {
      outgoingRinging = false;
      _outgoingParams = null;
    }
    if (callId != null && (wasIncoming || wasOutgoing)) {
      unawaited(_endCallKit(callId));
    }
    if (callId != null && _activeMeetCallId == callId) {
      _heartbeat?.cancel();
      _heartbeat = null;
      _activeMeetCallId = null;
      _mediaReadyCalls.remove(callId);
      endSignal.value = callId;
      // Close the live session too: when the call was minimised there is no
      // call screen listening to endSignal, and waiting for Jicofo's
      // single-participant timeout left a black window for ~20 s.
      if (CallSession.instance.client != null) {
        unawaited(CallSession.instance.end());
      }
    }
    if (data['active_call'] == null) {
      final conversationId = _asInt(data['conversation_id']);
      if (conversationId != null) _groupCalls.remove(conversationId);
    }
    notifyListeners();
  }

  void _onPushMessage(RemoteMessage message) {
    final data = message.data;
    if (data['call_event'] == 'incoming') {
      _presentFromData(data);
    } else if (data['call_event'] == 'cancel') {
      final callId = _asInt(data['call_id']);
      if (callId != null) {
        _handleRemoteEnd({
          'call_id': callId,
          'conversation_id': _asInt(data['conversation_id']) ?? 0,
          'active_call': null,
        });
      }
    }
  }

  Future<void> _presentFromData(Map<String, dynamic> data) async {
    final call = _callFromPushData(data);
    if (call == null) return;
    final callId = _asInt(call['call_id']);
    if (callId != null &&
        (_seenIncoming.contains(callId) || _acceptedCalls.contains(callId))) {
      return;
    }
    if (callId != null) _seenIncoming.add(callId);
    _incoming = call;
    notifyListeners();
    await _showCallKit(call);
  }

  Future<void> _presentIncoming(Map<String, dynamic> call) async {
    // Mobile rings through the FCM background handler; web/desktop only have
    // the WebSocket, so keep handling calls while the tab/window is in the
    // background.
    if (!_foreground && !isDesktopClient) return;
    final callId = _asInt(call['call_id']);
    if (callId != null &&
        (_seenIncoming.contains(callId) || _acceptedCalls.contains(callId))) {
      return;
    }
    if (callId != null) _seenIncoming.add(callId);
    if (_incoming?['call_id'] == call['call_id']) return;
    _incoming = call;
    notifyListeners();
    await _showCallKit(call);
  }

  Map<String, dynamic>? _callFromPushData(Map<String, dynamic> data) {
    final callId = _asInt(data['call_id']);
    if (callId == null) return null;
    final avatarId = _asInt(data['caller_avatar_media_id']);
    return {
      'call_id': callId,
      'scope': 'direct',
      'kind': data['kind'] ?? 'voice',
      'status': 'ringing',
      'direction': 'incoming',
      'room': data['room'],
      'server_url': data['server_url'],
      'conversation_id': _asInt(data['conversation_id']),
      'caller': {
        'user_id': _asInt(data['caller_user_id']),
        'account_id': _asInt(data['caller_account_id']),
        'display_name': data['caller_name'] ?? 'Panggilan',
        'handle': data['caller_handle'],
        'avatar_media_id': avatarId,
        'type_code': data['caller_type_code'] ?? 'personal',
      },
      'token': data['token'],
      'ring_token': data['ring_token'],
      'ring_timeout': _asInt(data['ring_timeout']) ?? 45,
    };
  }

  Future<void> _showCallKit(Map<String, dynamic> call) async {
    final callId = call['call_id'];
    unawaited(_ackRinging(callId, '${call['ring_token'] ?? ''}'));
    if (isDesktopClient) {
      await _showDesktopIncoming(call);
      return;
    }
    try {
      final active = await FlutterCallkitIncoming.activeCalls();
      if (active.any((item) => item.id == 'call-$callId')) return;
    } catch (_) {}
    final caller = call['caller'] is Map
        ? Map<String, dynamic>.from(call['caller'] as Map)
        : <String, dynamic>{};
    final avatarId = _asInt(caller['avatar_media_id']);
    final extra = <String, dynamic>{
      'call_id': '$callId',
      'conversation_id': '${call['conversation_id'] ?? 0}',
      'kind': '${call['kind'] ?? 'voice'}',
      'room': '${call['room'] ?? ''}',
      'server_url': '${call['server_url'] ?? ''}',
      'token': '${call['token'] ?? ''}',
      'caller_name': '${caller['display_name'] ?? 'Panggilan'}',
      'ring_token': '${call['ring_token'] ?? ''}',
      'api_base_url': AppConfig.apiBaseUrl,
      'access_token': _auth?.api.accessToken ?? '',
    };
    final avatarUrl = avatarId != null && avatarId > 0
        ? '${AppConfig.absoluteUrl('/api/v1/media/$avatarId')}?v='
            '${DateTime.now().millisecondsSinceEpoch}'
        : null;
    final params = CallKitParams(
      id: 'call-$callId',
      nameCaller: '${caller['display_name'] ?? 'Panggilan'}',
      appName: 'ByDerr Beta',
      avatar: avatarUrl,
      headers: _avatarHeaders(),
      handle: caller['handle'] != null ? '@${caller['handle']}' : null,
      type: call['kind'] == 'video' ? 1 : 0,
      duration: ((_asInt(call['ring_timeout']) ?? 45) * 1000),
      missedCallNotification: NotificationParams(
        showNotification: true,
        isShowCallback: true,
        subtitle: UiText.global('Panggilan tak terjawab'),
        callbackText: UiText.global('Hubungi lagi'),
      ),
      extra: extra,
      android: AndroidParams(
        isCustomNotification: true,
        isShowLogo: false,
        ringtonePath: 'system_ringtone_default',
        backgroundColor: '#0F6B57',
        actionColor: '#0F6B57',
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
        audioSessionMode: 'default',
        audioSessionActive: true,
        supportsHolding: false,
        supportsGrouping: false,
      ),
    );
    unawaited(_uploadDebug('callkit-avatar', '${call['room'] ?? ''}',
        'incoming;avatar=${avatarUrl ?? '-'};id=$avatarId'));
    try {
      await FlutterCallkitIncoming.showCallkitIncoming(params);
    } catch (error) {
      debugPrint('CallKit incoming failed: $error');
    }
  }

  /// Handles notification click actions (`?call_action=accept|decline&call_id=`)
  /// when the web app is opened from a push notification.
  void _handleWebCallAction() {
    final params = Uri.base.queryParameters;
    final action = params['call_action'];
    final callId = int.tryParse(params['call_id'] ?? '');
    if (action == null || callId == null) return;
    clearCallActionUrl();
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      final auth = _auth;
      if (auth == null) return;
      if (!auth.signedIn) {
        // Wait briefly for session restore before acting on the call.
        for (var i = 0; i < 30 && !auth.signedIn; i++) {
          await Future.delayed(const Duration(milliseconds: 200));
        }
      }
      if (action == 'accept') {
        await acceptIncomingCall(callId);
      } else if (action == 'decline') {
        await declineIncomingCall(callId);
      }
    });
  }

  Future<void> _showDesktopIncoming(Map<String, dynamic> call) async {
    final callId = _asInt(call['call_id']);
    final caller = call['caller'] is Map
        ? Map<String, dynamic>.from(call['caller'] as Map)
        : <String, dynamic>{};
    final name = '${caller['display_name'] ?? 'Panggilan'}';
    final video = '${call['kind'] ?? 'voice'}' == 'video';
    unawaited(showCallNotification(
      id: 'call-$callId',
      title: UiText.global(
        video ? 'Panggilan video masuk' : 'Panggilan suara masuk',
      ),
      body: name,
    ));
    unawaited(() async {
      try {
        await SystemSound.play(SystemSoundType.alert);
      } catch (_) {}
    }());
    if (_incomingRouteOpen) return;
    final nav = navigatorKey.currentState;
    if (nav == null) return;
    _incomingRouteOpen = true;
    try {
      await nav.push<void>(
        MaterialPageRoute<void>(
          fullscreenDialog: true,
          builder: (_) => IncomingCallScreen(call: call),
        ),
      );
    } finally {
      _incomingRouteOpen = false;
    }
  }

  /// Accept an incoming call from the web/desktop incoming-call screen.
  Future<void> acceptIncomingCall(int callId) async {
    await closeCallNotification('call-$callId');
    await _acceptIncoming({'call_id': callId});
  }

  /// Decline an incoming call from the web/desktop incoming-call screen.
  Future<void> declineIncomingCall(int callId) async {
    await closeCallNotification('call-$callId');
    await _declineCallId(callId);
  }

  Future<void> _ackRinging(dynamic callId, [String? ringToken]) async {
    final id = _asInt(callId);
    if (id == null) return;
    try {
      await _auth?.api.post('calls/$id/ringing', {
        if (ringToken != null && ringToken.isNotEmpty) 'ring_token': ringToken,
      });
    } catch (_) {}
  }

  Future<void> _endCallKit(int callId) async {
    if (isDesktopClient) return;
    _programmaticCallKitEnds.add(callId);
    try {
      await FlutterCallkitIncoming.endCall('call-$callId');
    } catch (_) {}
    try {
      // Finish any CallKit full-screen page left open (the user may have
      // opened it from the notification without answering).
      await PipService.dismissCallkitPage();
    } catch (_) {}
    try {
      await Future.delayed(const Duration(milliseconds: 200));
      await FlutterCallkitIncoming.endAllCalls();
    } catch (_) {
      // Ignore: the call may already be gone.
    } finally {
      Timer(const Duration(seconds: 3), () {
        _programmaticCallKitEnds.remove(callId);
      });
    }
  }

  void _onCallKitEvent(CallEvent? event) {
    switch (event) {
      case CallEventActionCallAccept(:final callKitParams):
        _acceptIncoming(
          Map<String, dynamic>.from(callKitParams.extra ?? {}),
        );
      case CallEventActionCallDecline(:final callKitParams):
        _declineIncoming(
          Map<String, dynamic>.from(callKitParams.extra ?? {}),
        );
      case CallEventActionCallEnded(:final callKitParams):
        _endIncoming(
          Map<String, dynamic>.from(callKitParams.extra ?? {}),
        );
      case CallEventActionCallTimeout(:final id):
        final callId = _callIdFromCallKitId(id);
        if (callId != null) _declineCallId(callId);
      default:
        break;
    }
  }

  int? _callIdFromCallKitId(String id) {
    if (id.startsWith('call-')) return int.tryParse(id.substring(5));
    return int.tryParse(id);
  }

  Future<void> _acceptIncoming(Map<String, dynamic> extra) async {
    final callId = _asInt(extra['call_id']);
    if (callId == null) return;
    if (_acceptedCalls.contains(callId)) return;
    final auth = _auth;
    if (auth == null || !auth.signedIn) {
      _pendingAccept = extra;
      return;
    }
    if (_joining) return;
    _joining = true;
    _acceptedCalls.add(callId);
    _seenIncoming.add(callId);
    _incoming = null;
    unawaited(closeCallNotification('call-$callId'));
    notifyListeners();
    try {
      final data = await auth.api.post('calls/$callId/answer');
      final call = data['call'] is Map
          ? Map<String, dynamic>.from(data['call'] as Map)
          : null;
      final jitsi = data['jitsi'] is Map
          ? Map<String, dynamic>.from(data['jitsi'] as Map)
          : null;
      _incoming = null;
      _active = call;
      notifyListeners();
      // Dismiss the native incoming UI so it cannot cover the call screen on
      // devices where the plugin leaves it open after accepting.
      await _endCallKit(callId);
      if (jitsi != null && call != null) {
        await joinJitsi(
          jitsi,
          kind: '${call['kind'] ?? 'voice'}',
          callId: callId,
        );
      }
    } catch (error) {
      debugPrint('Answer call failed: $error');
      await _endCallKit(callId);
    } finally {
      _joining = false;
    }
  }

  Future<void> _declineIncoming(Map<String, dynamic> extra) async {
    final callId = _asInt(extra['call_id']);
    if (callId != null) await _declineCallId(callId);
  }

  Future<void> _declineCallId(int callId) async {
    _incoming = null;
    unawaited(closeCallNotification('call-$callId'));
    notifyListeners();
    try {
      await _auth?.api.post('calls/$callId/decline');
    } catch (_) {
      // Best effort: the call may already have ended.
    } finally {
      await _endCallKit(callId);
    }
  }

  Future<void> _endIncoming(Map<String, dynamic> extra) async {
    final callId = _asInt(extra['call_id']);
    if (callId == null) return;
    if (_programmaticCallKitEnds.remove(callId)) return;
    if (_acceptedCalls.contains(callId)) {
      // Android dismisses the incoming CallKit UI when the call is accepted
      // and emits ACTION_CALL_ENDED for that dismissal. Before our media is
      // ready this is always that teardown, never the user hanging up; acting
      // on it ended freshly answered calls about a second after answering
      // (the "first video call returns to chat" bug). Only honour ENDED once
      // the in-app call screen reports media connected.
      if (!_mediaReadyCalls.contains(callId)) return;
      try {
        await _auth?.api.post('calls/$callId/end');
      } catch (_) {}
      if (_activeMeetCallId == callId) endSignal.value = callId;
      return;
    }
    if ('${extra['outgoing']}' == '1') {
      await cancelOutgoing(callId);
      return;
    }
    await _declineCallId(callId);
  }

  Future<void> _sendHeartbeat(int callId) async {
    try {
      final data = await _auth?.api.post('calls/$callId/heartbeat');
      final status = '${data?['status']}';
      if (status == 'ended' ||
          status == 'missed' ||
          status == 'declined' ||
          status == 'canceled') {
        _heartbeat?.cancel();
        if (_activeMeetCallId == callId) {
          endSignal.value = callId;
        }
      }
    } catch (_) {
      // Transient failures are fine; the backend only expires silent calls.
    }
  }

  // ----- Public actions ---------------------------------------------------

  Future<Map<String, dynamic>?> startDirectCall({
    required int accountId,
    required String kind,
    int? conversationId,
    int? callerAccountId,
  }) async {
    final auth = _auth;
    if (auth == null) return null;
    final data = await auth.api.post(
      'calls',
      {
        'account_id': accountId,
        'kind': kind,
        if (conversationId != null) 'conversation_id': conversationId,
      },
      callerAccountId != null ? '$callerAccountId' : null,
    );
    final call = data['call'] is Map
        ? Map<String, dynamic>.from(data['call'] as Map)
        : null;
    final jitsi = data['jitsi'] is Map
        ? Map<String, dynamic>.from(data['jitsi'] as Map)
        : null;
    if (call == null || jitsi == null) return null;
    _outgoing = call;
    notifyListeners();
    final callId = _asInt(call['call_id']);
    if (!isDesktopClient && callId != null) {
      final peer = call['peer'] is Map
          ? Map<String, dynamic>.from(call['peer'] as Map)
          : <String, dynamic>{};
      try {
        final peerAvatarId = _asInt(peer['avatar_media_id']);
        unawaited(_uploadDebug(
          'callkit-avatar',
          '${call['room'] ?? ''}',
          'outgoing;avatar=${peerAvatarId ?? 0}',
        ));
        outgoingRinging = call['delivered_at'] != null;
        _outgoingParams = CallKitParams(
          id: 'call-$callId',
          nameCaller: '${peer['display_name'] ?? 'Panggilan'}',
          appName: 'ByDerr Beta',
          avatar: peerAvatarId != null && peerAvatarId > 0
              ? '${AppConfig.absoluteUrl('/api/v1/media/$peerAvatarId')}?v='
                  '${DateTime.now().millisecondsSinceEpoch}'
              : null,
          headers: _avatarHeaders(),
          type: kind == 'video' ? 1 : 0,
          extra: {'call_id': '$callId', 'outgoing': '1'},
          callingNotification: NotificationParams(
            showNotification: true,
            isShowCallback: false,
            subtitle: outgoingRinging
                ? UiText.global('Berdering')
                : UiText.global('Memanggil…'),
          ),
          android: const AndroidParams(
            isCustomNotification: true,
            isShowLogo: false,
          ),
        );
        await FlutterCallkitIncoming.startCall(_outgoingParams!);
      } catch (_) {}
    }
    return {'call': call, 'jitsi': jitsi};
  }

  Future<void> _updateOutgoingNotification() async {
    if (isDesktopClient) return;
    final params = _outgoingParams;
    if (params == null) return;
    try {
      await FlutterCallkitIncoming.startCall(
        CallKitParams(
          id: params.id,
          nameCaller: params.nameCaller,
          appName: params.appName,
          avatar: params.avatar,
          headers: params.headers,
          type: params.type,
          extra: params.extra,
          callingNotification: NotificationParams(
            showNotification: true,
            isShowCallback: false,
            subtitle: UiText.global('Berdering'),
          ),
          android: params.android,
          ios: params.ios,
        ),
      );
    } catch (_) {}
  }

  Future<void> cancelOutgoing(int callId) async {
    _outgoing = null;
    _active = null;
    outgoingRinging = false;
    _outgoingParams = null;
    notifyListeners();
    await _endCallKit(callId);
    try {
      await _auth?.api.post('calls/$callId/end');
    } catch (_) {}
  }

  /// Fallback for a missed WebSocket event while an outgoing call rings.
  Future<void> refreshCall(int callId) async {
    if (_auth == null) return;
    try {
      final data = await _auth!.api.get('calls/$callId');
      if (data is! Map || data['call'] is! Map) return;
      final call = Map<String, dynamic>.from(data['call'] as Map);
      final status = '${call['status']}';
      if (status == 'answered') {
        final wasOutgoing = _outgoing != null &&
            _asInt(_outgoing?['call_id']) == callId;
        _outgoing = call;
        _active = call;
        _incoming = null;
        _acceptedCalls.add(callId);
        if (wasOutgoing && !isDesktopClient) {
          unawaited(FlutterCallkitIncoming.setCallConnected('call-$callId')
              .catchError((_) {}));
        }
      } else if (status == 'ringing') {
        if (_outgoing != null && _asInt(_outgoing!['call_id']) == callId) {
          _outgoing = call;
          if (call['delivered_at'] != null && !outgoingRinging) {
            outgoingRinging = true;
            _updateOutgoingNotification();
          }
        }
      } else if (status == 'ended' ||
          status == 'missed' ||
          status == 'canceled' ||
          status == 'declined') {
        final wasKnown = (_outgoing != null &&
                _asInt(_outgoing?['call_id']) == callId) ||
            (_active != null && _asInt(_active?['call_id']) == callId) ||
            (_incoming != null && _asInt(_incoming?['call_id']) == callId);
        _outgoing = null;
        _active = null;
        _incoming = null;
        outgoingRinging = false;
        _outgoingParams = null;
        if (wasKnown || status == 'ended') {
          unawaited(_endCallKit(callId));
        }
        if (_activeMeetCallId == callId) {
          _heartbeat?.cancel();
          _heartbeat = null;
          _activeMeetCallId = null;
          _mediaReadyCalls.remove(callId);
          endSignal.value = callId;
        }
      } else {
        return;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<Map<String, dynamic>?> startGroupCall(
    int conversationId, {
    String kind = 'voice',
    int? callerAccountId,
  }) async {
    final auth = _auth;
    if (auth == null) return null;
    final data = await auth.api.post(
      'conversations/$conversationId/call',
      {'kind': kind},
      callerAccountId != null ? '$callerAccountId' : null,
    );
    final jitsi = data['jitsi'] is Map
        ? Map<String, dynamic>.from(data['jitsi'] as Map)
        : null;
    final active = data['active_call'] is Map
        ? Map<String, dynamic>.from(data['active_call'] as Map)
        : null;
    if (active != null) {
      _groupCalls[conversationId] = active;
      notifyListeners();
    }
    if (jitsi == null || active == null) return null;
    final callId = _asInt(active['call_id']);
    await joinJitsi(
      jitsi,
      kind: '${active['kind'] ?? kind}',
      callId: callId,
      group: true,
    );
    return active;
  }

  Future<void> joinGroupCall(int conversationId, int callId) async {
    final auth = _auth;
    if (auth == null) return;
    final data = await auth.api.post('calls/$callId/join');
    final jitsi = data['jitsi'] is Map
        ? Map<String, dynamic>.from(data['jitsi'] as Map)
        : null;
    final active = data['active_call'] is Map
        ? Map<String, dynamic>.from(data['active_call'] as Map)
        : null;
    if (active != null) {
      _groupCalls[conversationId] = active;
      notifyListeners();
    }
    if (jitsi != null && active != null) {
      await joinJitsi(
        jitsi,
        kind: '${active['kind'] ?? 'voice'}',
        callId: callId,
        group: true,
      );
    }
  }

  Future<void> joinActiveCall(Map<String, dynamic> call) async {
    final callId = _asInt(call['call_id']);
    if (callId == null) return;
    try {
      final data = await _auth?.api.get('calls/$callId');
      final jitsi = data is Map && data['jitsi'] is Map
          ? Map<String, dynamic>.from(data['jitsi'] as Map)
          : null;
      if (jitsi != null) {
        await joinJitsi(
          jitsi,
          kind: '${call['kind'] ?? 'voice'}',
          callId: callId,
        );
      }
    } catch (_) {}
  }

  Future<void> joinJitsi(
    Map<String, dynamic> jitsi, {
    required String kind,
    int? callId,
    bool group = false,
  }) async {
    final serverUrl = '${jitsi['server_url'] ?? ''}';
    final room = '${jitsi['room'] ?? ''}';
    final token = '${jitsi['token'] ?? ''}';
    if (room.isEmpty) return;
    _activeMeetCallId = callId;
    _heartbeat?.cancel();
    if (!group && callId != null) {
      _heartbeat = Timer.periodic(const Duration(seconds: 20), (_) {
        _sendHeartbeat(callId);
      });
    }
    await _waitForForeground();
    _foreground = _appResumed;
    if (!_appResumed) {
      // Accepted from a notification while the app is still in the
      // background. Do not push the call route (it would never build and the
      // call would be ended); keep the call answered and let the resume retry
      // open the call screen as soon as the user returns to the app.
      _heartbeat?.cancel();
      _heartbeat = null;
      if (_activeMeetCallId == callId) _activeMeetCallId = null;
      notifyListeners();
      return;
    }
    var keepAlive = false;
    try {
      if (!kIsWeb &&
          (defaultTargetPlatform == TargetPlatform.android ||
              defaultTargetPlatform == TargetPlatform.iOS)) {
        await [Permission.microphone, Permission.camera].request();
      }
      final host = Uri.tryParse(serverUrl)?.host ?? '';
      final closeReason = await _joinWebrtc(
        serverUrl: serverUrl,
        host: host,
        room: room,
        token: token,
        kind: kind,
        callId: callId,
      );
      if (closeReason == CallScreenClose.minimized) {
        // The call keeps running in the mini window; CallSession ends it and
        // calls endCallFromSession() when the user really hangs up.
        keepAlive = true;
        return;
      }
    } finally {
      if (keepAlive) {
        notifyListeners();
        return;
      }
      _heartbeat?.cancel();
      _heartbeat = null;
      if (_activeMeetCallId == callId) _activeMeetCallId = null;
      if (callId != null) {
        _mediaReadyCalls.remove(callId);
        if (!isDesktopClient) {
          try {
            await FlutterCallkitIncoming.endCall('call-$callId');
          } catch (_) {}
        }
      }
      if (group && callId != null) {
        final conversationId = _groupConversationForCall(callId);
        try {
          await _auth?.api.post('calls/$callId/leave');
        } catch (_) {}
        if (conversationId != null) {
          await _refreshGroupCall(conversationId);
        }
      } else if (callId != null) {
        try {
          await _auth?.api.post('calls/$callId/end');
        } catch (_) {}
      }
      if (_active != null && _asInt(_active!['call_id']) == callId) {
        _active = null;
      }
      if (_outgoing != null && _asInt(_outgoing!['call_id']) == callId) {
        _outgoing = null;
      }
      notifyListeners();
    }
  }

  bool get _appResumed =>
      WidgetsBinding.instance.lifecycleState == AppLifecycleState.resumed;

  /// Waits until the activity is really resumed. CallKit accepts from a
  /// heads-up notification leave the app in the background, where pushing the
  /// call route never builds it (the callee stayed on the chat screen), so the
  /// activity is brought to the front first.
  Future<void> _waitForForeground() async {
    if (_appResumed) {
      await Future.delayed(const Duration(milliseconds: 350));
      return;
    }
    await PipService.bringToFront();
    var waited = 0;
    while (!_appResumed && waited < 20000) {
      if (waited == 4000 || waited == 10000) {
        await PipService.bringToFront();
      }
      await Future.delayed(const Duration(milliseconds: 200));
      waited += 200;
    }
    _foreground = _appResumed;
    await Future.delayed(const Duration(milliseconds: 350));
  }

  /// Opens the custom WebRTC call screen. Returns false when the connection
  /// could not be established so the caller can fall back to the Jitsi web view.
  Future<CallScreenClose?> _joinWebrtc({
    required String serverUrl,
    required String host,
    required String room,
    required String token,
    required String kind,
    int? callId,
  }) async {
    if (host.isEmpty) return CallScreenClose.ended;
    // The callee can accept from CallKit while the process is still starting,
    // so wait for the root navigator instead of failing the first call.
    NavigatorState? nav = navigatorKey.currentState;
    var waited = 0;
    while (nav == null && waited < 15000) {
      await Future.delayed(const Duration(milliseconds: 200));
      waited += 200;
      nav = navigatorKey.currentState;
    }
    if (nav == null) return CallScreenClose.ended;
    if (!_appResumed) {
      await _waitForForeground();
    }
    _foreground = _appResumed;
    final auth = _auth;
    final displayName =
        '${auth?.user?['display_name'] ?? auth?.user?['username'] ?? 'ByDerr Beta'}';
    final peerName = _peerDisplayName(callId);
    final peer = _peerAccount(callId);
    unawaited(() async {
      try {
        await _auth?.api.post(
          'me/call-debug',
          {
            'stage': 'call-screen-open',
            'room': room,
            'payload': 'waited=$waited ms'
          },
        );
      } catch (_) {}
    }());
    final result = await nav.push<CallScreenClose>(
      MaterialPageRoute<CallScreenClose>(
        builder: (_) => WebrtcCallScreen(
          serverUrl: serverUrl,
          host: host,
          xmppDomain: 'meet.jitsi',
          room: room,
          token: token,
          displayName: displayName,
          title: peerName.isNotEmpty
              ? peerName
              : UiText.global(
                  kind == 'video' ? 'Panggilan video' : 'Panggilan suara',
                ),
          video: kind == 'video',
          peer: peer,
          callId: callId,
          onConnected: () async {
            if (callId == null) return;
            _mediaReadyCalls.add(callId);
            if (isDesktopClient) return;
            try {
              await FlutterCallkitIncoming.setCallConnected('call-$callId');
            } catch (_) {}
          },
          onDebug: (stage, payload) {
            unawaited(() async {
              try {
                await _auth?.api.post(
                  'me/call-debug',
                  {'stage': stage, 'room': room, 'payload': payload},
                );
              } catch (_) {}
            }());
          },
        ),
        fullscreenDialog: true,
      ),
    );
    return result ?? CallScreenClose.ended;
  }

  Future<void> _uploadDebug(String stage, String room, String payload) async {
    try {
      await _auth?.api.post(
        'me/call-debug',
        {'stage': stage, 'room': room, 'payload': payload},
      );
    } catch (_) {}
  }

  /// Profile avatars are served by an authenticated endpoint, so the native
  /// CallKit UI needs the bearer token to load them.
  Map<String, dynamic>? _avatarHeaders() {
    final token = _auth?.api.accessToken;
    if (token == null || token.isEmpty) return null;
    return {'Authorization': 'Bearer $token'};
  }

  static int? _asInt(dynamic value) {
    if (value is int) return value;
    return int.tryParse('$value');
  }
}
