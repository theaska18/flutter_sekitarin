import 'dart:async';

import 'package:flutter/material.dart';

import '../ui/calls/mini_call_screen.dart';
import '../ui/calls/webrtc_call_screen.dart';
import 'call_service.dart';
import 'pip_service.dart';
import 'jitsi/jitsi_call_client.dart';

/// Where the call screen was closed: ended (hang up) or minimised into the
/// floating mini call window.
enum CallScreenClose { ended, minimized }

/// Arguments needed to open the call screen (and to reopen it from the mini
/// window).
class CallArgs {
  const CallArgs({
    required this.serverUrl,
    required this.host,
    required this.xmppDomain,
    required this.room,
    required this.token,
    required this.displayName,
    required this.title,
    required this.video,
    this.peer,
    this.callId,
    this.warm = false,
  });

  final String serverUrl;
  final String host;
  final String xmppDomain;
  final String room;
  final String token;
  final String displayName;
  final String title;
  final bool video;
  final Map<String, dynamic>? peer;
  final int? callId;
  final bool warm;
}

/// Owns the live [JitsiCallClient] so the call can outlive the full-screen
/// page: minimising pops the page, keeps the media running and shows the mini
/// call window over the rest of the app (chat, feed, ...).
class CallSession extends ChangeNotifier {
  CallSession._();

  static final CallSession instance = CallSession._();

  JitsiCallClient? client;
  CallArgs? args;
  bool minimized = false;
  String? error;
  OverlayEntry? _miniEntry;
  bool _ending = false;
  void Function(String stage, String payload)? _onDebug;

  /// Increments when the call ends (local hang-up or remote terminate) so the
  /// open call screen can close itself.
  final ValueNotifier<int> endedTick = ValueNotifier<int>(0);

  bool get hasCall => client != null;

  /// Returns the running client for [a], creating and connecting it when this
  /// is a new call.
  JitsiCallClient ensure(
    CallArgs a, {
    void Function(String stage, String payload)? onDebug,
  }) {
    _onDebug = onDebug;
    final existing = client;
    if (existing != null && args?.callId == a.callId && existing.error == null) {
      return existing;
    }
    existing?.hangUp();
    args = a;
    minimized = false;
    error = null;
    _ending = false;
    final created = JitsiCallClient(
      serverUrl: a.serverUrl,
      host: a.host,
      xmppDomain: a.xmppDomain,
      room: a.room,
      token: a.token,
      displayName: a.displayName,
      startWithVideo: a.video && !a.warm,
      warm: a.warm,
      onDebug: (stage, payload) => _onDebug?.call(stage, payload),
      onUpdate: notifyListeners,
      onConnected: () {
        if (!a.warm) {
          CallService.instance.markCallMediaReady(a.callId);
        }
        notifyListeners();
      },
      onEnded: _handleEnded,
      onFailed: (message) {
        error = message;
        notifyListeners();
      },
    );
    client = created;
    created.connect();
    if (!a.warm) {
      unawaited(PipService.setAutoEnter(true));
    }
    return created;
  }

  void _handleEnded() {
    if (_ending) return;
    _ending = true;
    removeMini();
    unawaited(PipService.closeIfInPip());
    final callId = args?.callId;
    client = null;
    args = null;
    minimized = false;
    unawaited(PipService.setAutoEnter(false));
    CallService.instance.endCallFromSession(callId);
    endedTick.value++;
    notifyListeners();
  }

  /// Unmute the warm session when the call is answered.
  Future<void> activate({required bool video}) async {
    final current = client;
    if (current == null) return;
    await current.activate(video: video);
    notifyListeners();
  }

  /// Close a pre-joined session that is being declined/cancelled.
  Future<void> endWarm(int? callId) async {
    if (callId == null) return;
    if (args?.callId != callId) return;
    final current = client;
    client = null;
    args = null;
    if (current != null) {
      await current.hangUp();
    }
    notifyListeners();
  }

  Future<void> end() async {
    removeMini();
    final current = client;
    if (current == null) {
      if (!_ending) _handleEnded();
      return;
    }
    await current.hangUp();
  }

  void minimize(BuildContext context) {
    if (client == null) return;
    minimized = true;
    showMini(context);
  }

  void showMini(BuildContext context) {
    removeMini();
    final overlay = Overlay.maybeOf(context, rootOverlay: true);
    if (overlay == null) return;
    _miniEntry = OverlayEntry(builder: (_) => const MiniCallScreen());
    overlay.insert(_miniEntry!);
  }

  void removeMini() {
    _miniEntry?.remove();
    _miniEntry = null;
  }

  /// Opens the full call screen again from the mini window.
  Future<void> expand() async {
    final a = args;
    final nav = CallService.navigatorKey.currentState;
    if (a == null || nav == null || client == null) return;
    removeMini();
    minimized = false;
    notifyListeners();
    await nav.push<CallScreenClose>(
      MaterialPageRoute<CallScreenClose>(
        builder: (_) => WebrtcCallScreen(
          serverUrl: a.serverUrl,
          host: a.host,
          xmppDomain: a.xmppDomain,
          room: a.room,
          token: a.token,
          displayName: a.displayName,
          title: a.title,
          video: a.video,
          peer: a.peer,
          callId: a.callId,
          onDebug: _onDebug,
        ),
        fullscreenDialog: true,
      ),
    );
  }
}
