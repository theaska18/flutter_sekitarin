import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../../services/call_service.dart';
import '../../services/livekit/livekit_call_client.dart';
import '../../services/call_session.dart';
import '../../services/pip_service.dart';
import '../../services/proximity_service.dart';
import '../widgets/account_avatar.dart';
import '../widgets/fit_video_view.dart';
import '../theme.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Custom in-call screen backed by flutter_webrtc + Jitsi XMPP signaling.
///
/// The layout follows the InfinityOne Flutter call UI: one-to-one stage with a
/// draggable picture-in-picture, grid/spotlight modes, animated layout
/// switches, auto-hiding top bar and dock, reaction menu, speaker/end popups,
/// participants sheet, call diagnostics and Android picture-in-picture when
/// the back button is pressed.
class WebrtcCallScreen extends StatefulWidget {
  const WebrtcCallScreen({
    super.key,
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
    this.onConnected,
    this.onDebug,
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
  final VoidCallback? onConnected;
  final void Function(String stage, String payload)? onDebug;

  @override
  State<WebrtcCallScreen> createState() => _WebrtcCallScreenState();
}

enum _CallLayout { auto, grid, spotlight }

class _RemoteView {
  _RemoteView({
    required this.renderer,
    required this.owner,
    required this.name,
    required this.audioMuted,
    required this.videoMuted,
  });

  final RTCVideoRenderer renderer;
  final String owner;
  final String name;
  final bool audioMuted;
  final bool videoMuted;

  String get key =>
      '${renderer.srcObject?.id ?? ''}|$owner|${renderer.hashCode}';
}

class _PendingReaction {
  _PendingReaction({
    required this.key,
    required this.emoji,
    required this.sender,
    required this.id,
  });

  final String key;
  final String emoji;
  final String sender;
  final int id;
}

class _WebrtcCallScreenState extends State<WebrtcCallScreen> {
  static const Color _surface = Color(0xFF111214);
  static const Color _surfaceHigh = Color(0xFF1E1F22);
  Color get _accent => context.sekitar.info;
  Color get _danger => context.sekitar.danger;
  Color get _success => context.sekitar.success;

  static const List<(String, String)> _reactionItems = [
    ('like', '👍'),
    ('clap', '👏'),
    ('laugh', '😀'),
    ('surprised', '😮'),
    ('boo', '🙁'),
    ('silence', '😶'),
    ('love', '💖'),
  ];

  final CallSession _session = CallSession.instance;
  LiveKitCallClient get _client => _session.client!;
  bool _connected = false;
  bool _closing = false;
  bool _popped = false;
  String? _error;
  bool _muted = false;
  bool _cameraOff = true;
  bool _speaker = true;

  bool _controlsVisible = true;
  Timer? _hideTimer;
  Timer? _tooltipTimer;
  String? _tooltip;

  bool _swapped = false;
  bool _frontCamera = true;
  bool _screenSharing = false;
  bool _recording = false;
  bool _recordingBusy = false;
  _CallLayout _layout = _CallLayout.auto;
  String? _pinnedOwner;
  bool _pipSupported = false;

  final List<_PendingReaction> _reactions = [];
  int _reactionSeq = 0;

  Offset _pipPosition = const Offset(16, 120);
  bool _pipTop = true;
  bool _pipRight = true;
  bool _pipDragging = false;

  bool _speakerMenuVisible = false;
  final LayerLink _speakerLink = LayerLink();
  OverlayEntry? _speakerOverlay;

  bool _endMenuVisible = false;
  final LayerLink _endLink = LayerLink();
  OverlayEntry? _endOverlay;

  @override
  void initState() {
    super.initState();
    if (_session.client == null) {
      _session.ensure(_args(), onDebug: widget.onDebug);
    } else {
      _session.client!.onDebug = widget.onDebug;
    }
    _client.onReaction = _onReaction;
    if (widget.video) unawaited(ProximityService.setScreenOn(true));
    _session.addListener(_onSessionUpdate);
    _session.endedTick.addListener(_onSessionEnded);
    _connected = _client.connected;
    _muted = _client.audioMuted;
    _cameraOff = _client.videoMuted;
    _speaker = _client.speakerOn;
    _frontCamera = _client.frontCamera;
    _screenSharing = _client.screenSharing;
    _error = _client.error;
    CallService.instance.endSignal.addListener(_onRemoteEnd);
    CallService.instance.markCallScreenVisible(widget.callId);
    PipService.ensureListening();
    PipService.inPip.addListener(_onPipChanged);
    PipService.isSupported().then((value) {
      if (mounted) setState(() => _pipSupported = value);
    });
    widget.onDebug?.call(
      'call-screen-visible',
      'video=${widget.video};pip=$_pipSupported',
    );
    _startHideTimer();
  }

  CallArgs _args() => CallArgs(
        serverUrl: widget.serverUrl,
        host: widget.host,
        xmppDomain: widget.xmppDomain,
        room: widget.room,
        token: widget.token,
        displayName: widget.displayName,
        title: widget.title,
        video: widget.video,
        peer: widget.peer,
        callId: widget.callId,
      );

  void _onPipChanged() {
    if (mounted) setState(() {});
  }

  void _onSessionUpdate() {
    if (!mounted || _session.client == null) return;
    final wasConnected = _connected;
    setState(() {
      _connected = _client.connected;
      _error = _client.error;
      _muted = _client.audioMuted;
      _cameraOff = _client.videoMuted;
      _speaker = _client.speakerOn;
      _frontCamera = _client.frontCamera;
      _screenSharing = _client.screenSharing;
    });
    if (!wasConnected && _connected) {
      unawaited(_syncProximity());
      _startHideTimer();
      widget.onConnected?.call();
    }
    if (_client.error != null && !_closing) {
      _scheduleFailureClose();
    }
  }

  void _scheduleFailureClose() {
    if (_closing) return;
    Future.delayed(const Duration(milliseconds: 6000), () async {
      if (!mounted || _closing) return;
      if (_session.client?.error == null) return;
      _closing = true;
      await _session.end();
    });
  }

  void _onSessionEnded() {
    if (!mounted || _popped) return;
    _popped = true;
    _closing = true;
    Navigator.of(context).pop(CallScreenClose.ended);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _pipPosition = _pipOffsetFor(
      top: _pipTop,
      right: _pipRight,
      controlsVisible: _controlsVisible,
    );
  }

  void _onRemoteEnd() {
    if (!mounted || _closing) return;
    if (CallService.instance.endSignal.value != widget.callId) return;
    CallService.instance.endSignal.value = null;
    unawaited(_session.end());
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _tooltipTimer?.cancel();
    _speakerOverlay?.remove();
    _speakerOverlay = null;
    _endOverlay?.remove();
    _endOverlay = null;
    unawaited(ProximityService.setEnabled(false));
    unawaited(ProximityService.setScreenOn(false));
    CallService.instance.endSignal.removeListener(_onRemoteEnd);
    CallService.instance.markCallScreenClosed(widget.callId);
    PipService.inPip.removeListener(_onPipChanged);
    _session.removeListener(_onSessionUpdate);
    _session.endedTick.removeListener(_onSessionEnded);
    if (!_session.minimized && _session.client != null) {
      unawaited(_session.end());
    }
    super.dispose();
  }

  // ---------------------------------------------------------------- actions

  Future<void> _hangUp() async {
    if (_closing) return;
    await _session.end();
  }

  /// Back / chevron: keep the call running in the floating mini window and
  /// return to the page the user came from (chat, feed, ...).
  void _minimizeCall() {
    if (_closing || _popped) return;
    if (_session.client == null) {
      _closing = true;
      Navigator.of(context).pop(CallScreenClose.ended);
      return;
    }
    _closing = true;
    _session.minimize(context);
    Navigator.of(context).pop(CallScreenClose.minimized);
  }

  void _showControls() {
    if (!_controlsVisible && mounted) {
      setState(() {
        _controlsVisible = true;
        _pipPosition = _pipOffsetFor(
          top: _pipTop,
          right: _pipRight,
          controlsVisible: true,
        );
      });
    }
    _startHideTimer();
  }

  void _startHideTimer() {
    _hideTimer?.cancel();
    if (!_connected) return;
    _hideTimer = Timer(const Duration(seconds: 6), () {
      if (!mounted) return;
      _hideSpeakerMenu();
      _hideEndMenu();
      setState(() {
        _controlsVisible = false;
        _pipPosition = _pipOffsetFor(
          top: _pipTop,
          right: _pipRight,
          controlsVisible: false,
        );
      });
    });
  }

  void _showTooltip(String text) {
    _tooltipTimer?.cancel();
    if (mounted) setState(() => _tooltip = text);
    _tooltipTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _tooltip = null);
    });
  }

  Future<void> _toggleMute() async {
    _showControls();
    await _client.toggleAudio();
    if (!mounted) return;
    setState(() => _muted = _client.audioMuted);
    _showTooltip(_muted
        ? UiText.t(context, 'Mikrofon dimatikan')
        : UiText.t(context, 'Mikrofon aktif'));
  }

  Future<void> _toggleCamera() async {
    _showControls();
    await _client.toggleVideo();
    if (!mounted) return;
    setState(() => _cameraOff = _client.videoMuted);
    _showTooltip(_cameraOff
        ? UiText.t(context, 'Kamera dimatikan')
        : UiText.t(context, 'Kamera aktif'));
  }

  Future<void> _flipCamera() async {
    _showControls();
    await _client.switchCamera();
    if (mounted) setState(() => _frontCamera = _client.frontCamera);
  }

  Future<void> _toggleScreenShare() async {
    await _client.toggleScreenShare();
    if (mounted) setState(() => _screenSharing = _client.screenSharing);
  }

  Future<void> _toggleSpeaker() async {
    _showControls();
    await _client.toggleSpeaker();
    if (!mounted) return;
    setState(() => _speaker = _client.speakerOn);
    await _syncProximity();
  }

  /// Voice calls use the earpiece, so the proximity sensor turns the screen
  /// off while the phone is held to the ear. Speaker/video keeps it on.
  Future<void> _syncProximity() async {
    if (widget.video) {
      await ProximityService.setEnabled(false);
      await ProximityService.setScreenOn(true);
      return;
    }
    // Voice on the earpiece uses the proximity sensor; speakerphone keeps the
    // display awake like a normal video call.
    await ProximityService.setScreenOn(_connected && _speaker);
    await ProximityService.setEnabled(_connected && !_speaker);
  }

  void _toggleSwap() {
    _showControls();
    setState(() => _swapped = !_swapped);
  }

  void _onReaction(String owner, List<String> keys) {
    if (!mounted) return;
    final sender = _client.nameForOwner(owner);
    for (final key in keys.take(2)) {
      final emoji = _reactionEmoji(key);
      if (emoji == null) continue;
      final item = _PendingReaction(
        key: key,
        emoji: emoji,
        sender: sender.isEmpty || owner == _client.nick
            ? UiText.t(context, 'Anda')
            : sender,
        id: ++_reactionSeq,
      );
      setState(() => _reactions.add(item));
      Timer(const Duration(milliseconds: 2600), () {
        if (mounted) setState(() => _reactions.remove(item));
      });
    }
  }

  String? _reactionEmoji(String key) {
    for (final item in _reactionItems) {
      if (item.$1 == key) return item.$2;
    }
    return null;
  }

  Future<void> _sendReaction(String key) async {
    _showControls();
    _client.sendReaction(key);
  }

  // ----------------------------------------------------------------- layout

  double get _safeTop {
    final media = MediaQuery.of(context);
    return media.viewPadding.top > media.padding.top
        ? media.viewPadding.top
        : media.padding.top;
  }

  double _dockOffset(BuildContext context) =>
      MediaQuery.of(context).padding.bottom + 114;

  Size get _pipSize {
    final media = MediaQuery.of(context);
    final portrait = media.size.height >= media.size.width;
    final big = _controlsVisible;
    if (portrait) {
      return big ? const Size(126, 172) : const Size(96, 132);
    }
    return big ? const Size(168, 118) : const Size(128, 88);
  }

  Offset _pipOffsetFor({
    required bool top,
    required bool right,
    required bool controlsVisible,
  }) {
    final media = MediaQuery.of(context);
    final size = _pipSize;
    final topInset = _safeTop + 70;
    final bottomInset = _dockOffset(context) + 12;
    final y = top ? topInset : media.size.height - size.height - bottomInset;
    final x = right ? media.size.width - size.width - 12 : 12.0;
    return Offset(x, y);
  }

  Offset _clampPip(Offset value) {
    final media = MediaQuery.of(context);
    final size = _pipSize;
    final minY = _safeTop + 60;
    final maxY = media.size.height - size.height - _dockOffset(context);
    return Offset(
      value.dx.clamp(8.0, media.size.width - size.width - 8),
      value.dy.clamp(minY, maxY < minY ? minY : maxY),
    );
  }

  List<String> get _peerNames => _client.participants
      .where(
          (p) => p.nickName.trim().isNotEmpty && p.nickName.trim() != 'focus')
      .map((p) => p.nickName.trim())
      .toSet()
      .toList();

  String get _peerName {
    final names = _peerNames;
    return names.isEmpty ? widget.title : names.first;
  }

  List<_RemoteView> get _remoteViews {
    final owners = _client.rendererOwners;
    final names = _peerNames;
    final views = <_RemoteView>[];
    var index = 0;
    for (final renderer in _client.activeVideoRenderers) {
      final rawStreamId = renderer.srcObject?.id;
      final streamId = rawStreamId ?? '';
      final owner = owners[streamId] ?? '';
      final name = _client.nameForOwner(owner);
      views.add(
        _RemoteView(
          renderer: renderer,
          owner: owner,
          name: name.isNotEmpty
              ? name
              : (index < names.length ? names[index] : _peerName),
          audioMuted: _client.audioMutedFor(owner),
          videoMuted:
              _client.videoMutedFor(owner) || renderer.srcObject == null,
        ),
      );
      index++;
    }
    return views;
  }

  String _initials(String name) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '?';
    final words =
        cleaned.split(RegExp(r'\s+')).where((word) => word.isNotEmpty).toList();
    if (words.length >= 2) {
      return (words[0].characters.first + words[1].characters.first)
          .toUpperCase();
    }
    final chars = cleaned.characters;
    return chars.take(2).toString().toUpperCase();
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    if (_session.client == null) return const SizedBox.shrink();
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _minimizeCall();
      },
      child: AppScaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _showControls,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: _buildStage(),
                ),
              ),
              if (!PipService.inPip.value) ...[
                _buildReactionOverlay(),
                _buildTopBar(context),
                _buildStatusOverlays(context),
                _buildControlDock(context),
              ],
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStage() {
    final views = _remoteViews;
    if (!_client.connected && !_connected) {
      return _buildConnecting();
    }
    if (views.isEmpty) {
      if (_peerNames.isEmpty) return _buildAlone();
      return _buildVoiceStage();
    }
    final layout = _resolvedLayout(views);
    if (layout == _CallLayout.spotlight && views.length > 1) {
      return _buildSpotlight(views);
    }
    if (layout == _CallLayout.grid || views.length > 1) {
      return _buildGrid(views);
    }
    return _buildOneToOne(views.first);
  }

  _CallLayout _resolvedLayout(List<_RemoteView> views) {
    if (_layout != _CallLayout.auto) return _layout;
    return views.length > 1 ? _CallLayout.grid : _CallLayout.spotlight;
  }

  Widget _buildReactionOverlay() {
    if (_reactions.isEmpty) return const SizedBox.shrink();
    return Positioned(
      left: 0,
      right: 0,
      bottom: _dockOffset(context) + 90,
      child: IgnorePointer(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final reaction in _reactions)
              _ReactionBubble(
                key: ValueKey(reaction.id),
                emoji: reaction.emoji,
                sender: reaction.sender,
              ),
          ],
        ),
      ),
    );
  }

  Widget _localCameraBackdrop() {
    if (_cameraOff || _client.localRenderer.srcObject == null) {
      return const ColoredBox(color: Color(0xFF0A0B0D));
    }
    return RTCVideoView(
      _client.localRenderer,
      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
      mirror: _frontCamera,
    );
  }

  Widget _withLocalBackdrop(Widget child) {
    return Stack(
      fit: StackFit.expand,
      children: [
        _localCameraBackdrop(),
        const DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0x73000000), Color(0xBF000000)],
            ),
          ),
        ),
        Center(child: child),
      ],
    );
  }

  Widget _buildConnecting() {
    return _withLocalBackdrop(
      Padding(
        padding: const EdgeInsets.symmetric(horizontal: 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(
              width: 34,
              height: 34,
              child: ProgressRing(
                activeColor: Color(0xB3FFFFFF),
                strokeWidth: 2.6,
              ),
            ),
            const SizedBox(height: 16),
            Text(
              _peerName,
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Colors.white,
                fontSize: 20,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              UiText.t(context, 'Menghubungkan panggilan…'),
              style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 14),
            ),
            if (_client.stage.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _client.stage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Color(0x61FFFFFF), fontSize: 12),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              _pill(
                icon: FluentIcons.error_badge,
                color: _danger,
                text: _error!,
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildAlone() {
    if (!_cameraOff && _client.localRenderer.srcObject != null) {
      return Stack(
        fit: StackFit.expand,
        children: [
          _localCameraBackdrop(),
          Positioned(
            left: 16,
            right: 16,
            top: _safeTop + 86,
            child: Center(
              child: _pill(
                icon: FluentIcons.people,
                color: Color(0xB3FFFFFF),
                text: UiText.t(context, 'Menunggu peserta lain bergabung'),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: _dockOffset(context) + 24,
            child: Center(child: _alonePanel(compact: true)),
          ),
        ],
      );
    }
    return _withLocalBackdrop(_alonePanel(compact: false));
  }

  Widget _alonePanel({required bool compact}) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 16 : 0,
        vertical: compact ? 14 : 0,
      ),
      decoration: compact
          ? BoxDecoration(
              color: Colors.black.withValues(alpha: 0.6),
              borderRadius: BorderRadius.circular(16),
            )
          : null,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (!compact) ...[
            const Icon(
              FluentIcons.people,
              size: 64,
              color: Color(0xB3FFFFFF),
            ),
            const SizedBox(height: 16),
          ],
          Text(
            UiText.t(context, 'Anda satu-satunya di sini'),
            textAlign: TextAlign.center,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Text(
            UiText.t(
                context, 'Tunggu peserta lain bergabung ke panggilan ini.'),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Color(0xB3FFFFFF), fontSize: 13),
          ),
        ],
      ),
    );
  }

  Widget _buildVoiceStage() {
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF0A0B0D)),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              _avatarFor(_peerName, 52),
              const SizedBox(height: 16),
              Text(
                _peerName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                UiText.t(context, 'Kamera peserta tidak aktif'),
                style: const TextStyle(color: Color(0x8AFFFFFF), fontSize: 13),
              ),
            ],
          ),
        ),
        if (!_cameraOff)
          Positioned(
            right: 12,
            bottom: _dockOffset(context) + 12,
            child: _pipTile(
              key: const ValueKey('voice-pip'),
              size: _pipSize,
              renderer: _client.localRenderer,
              name: UiText.t(context, 'Anda'),
              videoMuted: false,
              audioMuted: _muted,
              isSelf: true,
              showFlip: _controlsVisible,
            ),
          ),
      ],
    );
  }

  Widget _buildOneToOne(_RemoteView remote) {
    final mainIsLocal = _swapped;
    final pipRenderer = mainIsLocal ? remote.renderer : _client.localRenderer;
    return Stack(
      children: [
        Positioned.fill(
          child: AnimatedSwitcher(
            duration: const Duration(milliseconds: 260),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: ScaleTransition(
                scale: Tween<double>(begin: 0.96, end: 1).animate(animation),
                child: child,
              ),
            ),
            child: mainIsLocal
                ? _fullVideoTile(
                    key: const ValueKey('main-local'),
                    renderer: _client.localRenderer,
                    name: UiText.t(context, 'Anda'),
                    audioMuted: _muted,
                    videoMuted: _cameraOff,
                    isSelf: true,
                    showFlip: _controlsVisible,
                  )
                : _fullVideoTile(
                    key: ValueKey('main-${remote.key}'),
                    renderer: remote.renderer,
                    name: remote.name,
                    audioMuted: remote.audioMuted,
                    videoMuted: remote.videoMuted,
                  ),
          ),
        ),
        if (!PipService.inPip.value &&
            !(mainIsLocal ? remote.videoMuted : _cameraOff))
          AnimatedPositioned(
            duration: _pipDragging
                ? Duration.zero
                : const Duration(milliseconds: 220),
            curve: Curves.easeOutCubic,
            left: _pipPosition.dx,
            top: _pipPosition.dy,
            child: GestureDetector(
              onPanStart: (_) {
                _showControls();
                setState(() => _pipDragging = true);
              },
              onPanUpdate: (details) {
                _showControls();
                setState(() {
                  _pipPosition = _clampPip(_pipPosition + details.delta);
                });
              },
              onPanEnd: (_) {
                final media = MediaQuery.of(context);
                final size = _pipSize;
                final center = Offset(
                  _pipPosition.dx + size.width / 2,
                  _pipPosition.dy + size.height / 2,
                );
                final top = center.dy < media.size.height / 2;
                final right = center.dx >= media.size.width / 2;
                setState(() {
                  _pipDragging = false;
                  _pipTop = top;
                  _pipRight = right;
                  _pipPosition = _pipOffsetFor(
                    top: top,
                    right: right,
                    controlsVisible: _controlsVisible,
                  );
                });
                _startHideTimer();
              },
              onTap: _toggleSwap,
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 240),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale:
                        Tween<double>(begin: 1.08, end: 1).animate(animation),
                    child: child,
                  ),
                ),
                child: _pipTile(
                  key: ValueKey('pip-$mainIsLocal'),
                  size: _pipSize,
                  renderer: pipRenderer,
                  name: mainIsLocal ? remote.name : UiText.t(context, 'Anda'),
                  videoMuted: mainIsLocal ? remote.videoMuted : _cameraOff,
                  audioMuted: mainIsLocal ? remote.audioMuted : _muted,
                  isSelf: !mainIsLocal,
                  showFlip: !mainIsLocal && _controlsVisible,
                ),
              ),
            ),
          ),
        Positioned(
          left: 16,
          right: 16,
          bottom: _dockOffset(context) + 4,
          child: Center(
            child: _nameChip(
              context,
              mainIsLocal ? UiText.t(context, 'Anda') : remote.name,
              mainIsLocal ? _muted : remote.audioMuted,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(List<_RemoteView> views) {
    final tiles = <Widget>[
      for (final view in views)
        _participantTile(
          key: ValueKey('grid-${view.key}'),
          name: view.name,
          renderer: view.renderer,
          audioMuted: view.audioMuted,
          videoMuted: view.videoMuted,
          onTap: view.owner.isEmpty
              ? null
              : () => setState(() {
                    _pinnedOwner = view.owner;
                    _layout = _CallLayout.spotlight;
                  }),
        ),
      _participantTile(
        key: const ValueKey('grid-self'),
        name: UiText.t(context, 'Anda'),
        renderer: _client.localRenderer,
        audioMuted: _muted,
        videoMuted: _cameraOff,
        isSelf: true,
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        final count = tiles.length;
        final portrait = constraints.maxHeight >= constraints.maxWidth;
        final columns = !portrait
            ? (count > 4 ? 3 : 2)
            : (count <= 2 ? 1 : (count <= 4 ? 2 : 3));
        return Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            _safeTop + 74,
            12,
            _dockOffset(context),
          ),
          child: GridView.count(
            crossAxisCount: columns,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: portrait ? 1.0 : 1.35,
            children: tiles,
          ),
        );
      },
    );
  }

  Widget _buildSpotlight(List<_RemoteView> views) {
    var main = views.first;
    final pinned = _pinnedOwner;
    if (pinned != null) {
      for (final view in views) {
        if (view.owner == pinned) {
          main = view;
          break;
        }
      }
    } else if (_client.dominantSpeakerOwner.isNotEmpty) {
      for (final view in views) {
        if (view.owner == _client.dominantSpeakerOwner) {
          main = view;
          break;
        }
      }
    }
    final others = views.where((view) => view.key != main.key).toList();
    return Column(
      children: [
        Expanded(
          child: Padding(
            padding: EdgeInsets.fromLTRB(8, _safeTop + 66, 8, 0),
            child: AnimatedSwitcher(
              duration: const Duration(milliseconds: 260),
              transitionBuilder: (child, animation) => FadeTransition(
                opacity: animation,
                child: ScaleTransition(
                  scale: Tween<double>(begin: 0.97, end: 1).animate(animation),
                  child: child,
                ),
              ),
              child: _participantTile(
                key: ValueKey('spot-${main.key}'),
                name: main.name,
                renderer: main.renderer,
                audioMuted: main.audioMuted,
                videoMuted: main.videoMuted,
                compactRadius: true,
              ),
            ),
          ),
        ),
        SizedBox(
          height: 104,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(8, 6, 8, 0),
            children: [
              for (final view in others)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: SizedBox(
                    width: 140,
                    child: _participantTile(
                      key: ValueKey('strip-${view.key}'),
                      name: view.name,
                      renderer: view.renderer,
                      audioMuted: view.audioMuted,
                      videoMuted: view.videoMuted,
                      onTap: () => setState(() => _pinnedOwner = view.owner),
                    ),
                  ),
                ),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: SizedBox(
                  width: 140,
                  child: _participantTile(
                    key: const ValueKey('strip-self'),
                    name: UiText.t(context, 'Anda'),
                    renderer: _client.localRenderer,
                    audioMuted: _muted,
                    videoMuted: _cameraOff,
                    isSelf: true,
                  ),
                ),
              ),
            ],
          ),
        ),
        SizedBox(height: _dockOffset(context) - 16),
      ],
    );
  }

  Widget _participantTile({
    required Key key,
    required String name,
    required RTCVideoRenderer renderer,
    required bool audioMuted,
    required bool videoMuted,
    bool isSelf = false,
    bool compactRadius = false,
    VoidCallback? onTap,
  }) {
    final showVideo =
        !videoMuted && renderer.srcObject != null && !(isSelf && _cameraOff);
    final radius = compactRadius ? 18.0 : 16.0;
    return GestureDetector(
      key: key,
      onTap: onTap,
      child: Container(
        decoration: BoxDecoration(
          color: _surfaceHigh,
          borderRadius: BorderRadius.circular(radius),
          border: Border.all(color: Color(0x1AFFFFFF)),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(radius - 1),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (showVideo)
                RepaintBoundary(
                  child: FitVideoView(
                    renderer: renderer,
                    mirror: isSelf && _frontCamera,
                    mirrorFill: !PipService.inPip.value,
                  ),
                )
              else
                Center(child: _avatarFor(name, 34)),
              Positioned(
                left: 8,
                bottom: 8,
                right: 8,
                child: Row(
                  children: [
                    Flexible(child: _nameChip(context, name, audioMuted)),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _fullVideoTile({
    required Key key,
    required RTCVideoRenderer renderer,
    required String name,
    required bool audioMuted,
    required bool videoMuted,
    bool isSelf = false,
    bool showFlip = false,
  }) {
    final showVideo = !videoMuted && renderer.srcObject != null;
    return GestureDetector(
      key: key,
      behavior: HitTestBehavior.opaque,
      onDoubleTap: _toggleSwap,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showVideo)
              RepaintBoundary(
                child: FitVideoView(
                  renderer: renderer,
                  mirror: isSelf && _frontCamera,
                  mirrorFill: !PipService.inPip.value,
                ),
              )
            else
              Center(child: _avatarFor(name, 48)),
            if (showFlip)
              Positioned(
                top: 10,
                right: 10,
                child: _pipActionButton(
                  icon: FluentIcons.camera,
                  size: 36,
                  onTap: _cameraOff ? null : _flipCamera,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pipTile({
    required Key key,
    required Size size,
    required RTCVideoRenderer renderer,
    required String name,
    required bool videoMuted,
    required bool audioMuted,
    required bool isSelf,
    bool showFlip = false,
  }) {
    final showVideo = !videoMuted && renderer.srcObject != null;
    return AnimatedContainer(
      key: key,
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Color(0x3DFFFFFF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.4),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(13),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showVideo)
              RepaintBoundary(
                child: Transform.scale(
                  scale: 1.04,
                  child: RTCVideoView(
                    renderer,
                    objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                    mirror: isSelf && _frontCamera,
                  ),
                ),
              )
            else
              Center(child: _avatarFor(name, 24)),
            Positioned(
              left: 6,
              bottom: 6,
              child: _nameChip(context, name, audioMuted, compact: true),
            ),
            if (showFlip)
              Positioned(
                right: 6,
                bottom: 6,
                child: _pipActionButton(
                  icon: FluentIcons.camera,
                  size: 32,
                  onTap: _cameraOff ? null : _flipCamera,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _pipActionButton({
    required IconData icon,
    required VoidCallback? onTap,
    double size = 30,
  }) {
    return Button(
      onPressed: onTap,
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(
            onTap == null ? Color(0x42000000) : Color(0x8A000000)),
        shape: const WidgetStatePropertyAll(CircleBorder()),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      child: SizedBox(
        width: size,
        height: size,
        child: Icon(
          icon,
          color: onTap == null ? Color(0x61FFFFFF) : Colors.white,
          size: size * 0.55,
        ),
      ),
    );
  }

  /// Peer profile photo when known (1:1 calls), initials otherwise.
  Widget _avatarFor(String name, double radius) {
    final peer = widget.peer ?? _session.args?.peer;
    final avatarId = peer?['avatar_media_id'];
    final isKnownPeer = _remoteViews.length <= 1 && name == _peerName;
    if (avatarId is int && isKnownPeer) {
      return AccountAvatar(
        account: peer,
        token: CallService.instance.accessToken,
        radius: radius,
      );
    }
    return _initialsAvatar(_initials(name), radius);
  }

  Widget _initialsAvatar(String initials, double radius) {
    return Container(
      width: radius * 2,
      height: radius * 2,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _accent.withValues(alpha: 0.25),
        shape: BoxShape.circle,
      ),
      child: Text(
        initials,
        style: TextStyle(
          color: Colors.white,
          fontSize: radius * 0.8,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _nameChip(
    BuildContext context,
    String name,
    bool muted, {
    bool compact = false,
  }) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 4,
      ),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.55),
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            muted ? FluentIcons.mic_off : FluentIcons.microphone,
            color: muted ? _danger : Color(0xB3FFFFFF),
            size: compact ? 10 : 13,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              name.isEmpty ? UiText.t(context, 'Peserta') : name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white,
                fontSize: compact ? 10 : 12,
                fontWeight: FontWeight.w500,
              ),
            ),
          ),
        ],
      ),
    );
  }

  // ---------------------------------------------------------------- top bar

  Widget _buildTopBar(BuildContext context) {
    final topInset = _safeTop;
    return Positioned(
      top: 0,
      left: 0,
      right: 0,
      child: AnimatedOpacity(
        opacity: _controlsVisible ? 1 : 0,
        duration: const Duration(milliseconds: 200),
        child: IgnorePointer(
          ignoring: !_controlsVisible,
          child: Container(
            padding: EdgeInsets.fromLTRB(8, topInset + 6, 8, 18),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xCC000000), Colors.transparent],
              ),
            ),
            child: Row(
              children: [
                _topIconButton(
                  icon: FluentIcons.chevron_down,
                  tooltip: UiText.t(context, 'Perkecil'),
                  onTap: _minimizeCall,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        _peerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 15,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          Text(
                            _connected ? _client.callDuration : '--:--',
                            style: const TextStyle(
                              color: Color(0xB3FFFFFF),
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            _connected ? FluentIcons.circle_fill : FluentIcons.plug_disconnected,
                            size: _connected ? 7 : 12,
                            color: _connected ? _success : _danger,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _connected
                                ? UiText.t(context, 'Terhubung')
                                : UiText.t(context, 'Menghubungkan'),
                            style: TextStyle(
                              color: _connected ? Color(0x99FFFFFF) : _danger,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _topIconButton(
                  icon: FluentIcons.people,
                  tooltip: UiText.t(context, 'Peserta'),
                  badge: '${_peerNames.length + 1}',
                  onTap: _showParticipants,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _topIconButton({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    String? badge,
  }) {
    return Tooltip(
      message: tooltip,
      child: Semantics(
        button: true,
        label: tooltip,
        child: Button(
          onPressed: onTap,
          style: ButtonStyle(
            backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
            shape: const WidgetStatePropertyAll(CircleBorder()),
            padding: const WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          child: SizedBox(
            width: 44,
            height: 44,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Center(
                  child: Container(
                    width: 38,
                    height: 38,
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.35),
                      shape: BoxShape.circle,
                    ),
                    child: Icon(icon, color: Colors.white, size: 22),
                  ),
                ),
                if (badge != null)
                  Positioned(
                    right: 0,
                    top: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 5,
                        vertical: 1,
                      ),
                      decoration: BoxDecoration(
                        color: _accent,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        badge,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // --------------------------------------------------------- status pills

  Widget _buildStatusOverlays(BuildContext context) {
    final top = _safeTop + 74;
    return Stack(
      children: [
        if (!_connected)
          Positioned(
            top: top,
            left: 0,
            right: 0,
            child: Center(
              child: _pill(
                icon: FluentIcons.wifi,
                color: _accent,
                text: UiText.t(context, 'Menghubungkan…'),
              ),
            ),
          ),
        if (_error != null)
          Positioned(
            top: top + 42,
            left: 16,
            right: 16,
            child: Center(
              child: _pill(
                icon: FluentIcons.error_badge,
                color: _danger,
                text: _error!,
              ),
            ),
          ),
        if (_tooltip != null)
          Positioned(
            top: top + (_error != null ? 84 : 42),
            left: 16,
            right: 16,
            child: Center(
              child: _pill(
                icon: FluentIcons.info,
                color: Color(0xB3FFFFFF),
                text: _tooltip!,
              ),
            ),
          ),
      ],
    );
  }

  Widget _pill({
    required IconData icon,
    required Color color,
    required String text,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: Color(0x1FFFFFFF)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, color: color, size: 14),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              text,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(color: Colors.white, fontSize: 12),
            ),
          ),
        ],
      ),
    );
  }

  // ------------------------------------------------------------ control dock

  Widget _buildControlDock(BuildContext context) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: AnimatedSlide(
        offset: _controlsVisible ? Offset.zero : const Offset(0, 0.25),
        duration: const Duration(milliseconds: 220),
        child: AnimatedOpacity(
          opacity: _controlsVisible ? 1 : 0,
          duration: const Duration(milliseconds: 180),
          child: IgnorePointer(
            ignoring: !_controlsVisible,
            child: Container(
              decoration: const BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  colors: [Colors.transparent, Color(0xE6000000)],
                ),
              ),
              padding: EdgeInsets.only(
                top: 22,
                bottom: MediaQuery.of(context).padding.bottom + 14,
              ),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  const gap = 6.0;
                  const cameraExtra = 26.0;
                  const horizontal = 32.0;
                  final size = ((constraints.maxWidth -
                              horizontal -
                              gap * 4 -
                              cameraExtra) /
                          5)
                      .clamp(42.0, 56.0);
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _dockButton(
                          icon: _muted ? FluentIcons.mic_off : FluentIcons.microphone,
                          label: _muted
                              ? UiText.t(context, 'Bisukan')
                              : UiText.t(context, 'Mikrofon'),
                          active: _muted,
                          size: size,
                          onTap: _toggleMute,
                        ),
                        SizedBox(width: gap),
                        CompositedTransformTarget(
                          link: _speakerLink,
                          child: _dockButton(
                            icon: _speaker
                                ? FluentIcons.speakers
                                : FluentIcons.phone,
                            label: _speaker
                                ? UiText.t(context, 'Speaker')
                                : UiText.t(context, 'Telepon'),
                            size: size,
                            onTap: () {
                              _showControls();
                              if (_speakerMenuVisible) {
                                _hideSpeakerMenu();
                              } else {
                                _showSpeakerMenu();
                              }
                            },
                          ),
                        ),
                        SizedBox(width: gap),
                        SizedBox(
                          width: size + cameraExtra,
                          child: Stack(
                            children: [
                              Center(
                                child: _dockButton(
                                  icon: _cameraOff
                                      ? FluentIcons.video_off
                                      : FluentIcons.video,
                                  label: UiText.t(context, 'Kamera'),
                                  active: _cameraOff,
                                  size: size,
                                  onTap: _toggleCamera,
                                ),
                              ),
                              Positioned(
                                top: 0,
                                right: 0,
                                child: _pipActionButton(
                                  icon: FluentIcons.camera,
                                  size: (size * 0.62).clamp(30.0, 38.0),
                                  onTap: _cameraOff ? null : _flipCamera,
                                ),
                              ),
                            ],
                          ),
                        ),
                        SizedBox(width: gap),
                        _dockButton(
                          icon: FluentIcons.more_vertical,
                          label: UiText.t(context, 'Lainnya'),
                          size: size,
                          onTap: _showMoreMenu,
                        ),
                        SizedBox(width: gap),
                        CompositedTransformTarget(
                          link: _endLink,
                          child: _dockButton(
                            icon: FluentIcons.decline_call,
                            label: UiText.t(context, 'Akhiri'),
                            danger: true,
                            size: size,
                            onTap: _hangUp,
                            onLongPress: () {
                              _showControls();
                              if (_endMenuVisible) {
                                _hideEndMenu();
                              } else {
                                _showEndMenu();
                              }
                            },
                          ),
                        ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _dockButton({
    required IconData icon,
    required String label,
    VoidCallback? onTap,
    VoidCallback? onLongPress,
    bool active = false,
    bool danger = false,
    double size = 56,
  }) {
    final background = danger
        ? _danger
        : active
            ? _danger.withValues(alpha: 0.22)
            : _surfaceHigh.withValues(alpha: 0.92);
    final iconColor = danger
        ? Colors.white
        : active
            ? _danger
            : Colors.white;
    return Semantics(
      button: true,
      label: label,
      child: Tooltip(
        message: label,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Button(
              onPressed: onTap,
              onLongPress: onLongPress,
              style: ButtonStyle(
                backgroundColor: WidgetStatePropertyAll(
                  onTap == null ? background.withValues(alpha: 0.4) : background,
                ),
                shape: const WidgetStatePropertyAll(CircleBorder()),
                padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              ),
              child: SizedBox(
                width: size,
                height: size,
                child: Icon(
                  icon,
                  color: iconColor,
                  size: size * 0.46,
                ),
              ),
            ),
            const SizedBox(height: 3),
            Text(
              label,
              style: TextStyle(
                color: onTap == null ? Color(0x61FFFFFF) : Color(0xB3FFFFFF),
                fontSize: 10,
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------- speaker overlay

  void _showSpeakerMenu() {
    _hideEndMenu();
    _speakerOverlay?.remove();
    _speakerOverlay = null;
    if (!mounted) return;
    _speakerOverlay = OverlayEntry(
      builder: (context) => _buildSpeakerOverlay(context),
    );
    Overlay.of(context).insert(_speakerOverlay!);
    setState(() => _speakerMenuVisible = true);
  }

  void _hideSpeakerMenu() {
    _speakerOverlay?.remove();
    _speakerOverlay = null;
    if (mounted && _speakerMenuVisible) {
      setState(() => _speakerMenuVisible = false);
    }
  }

  Widget _buildSpeakerOverlay(BuildContext context) {
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _hideSpeakerMenu,
              child: const SizedBox.expand(),
            ),
          ),
          CompositedTransformFollower(
            link: _speakerLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.topCenter,
            followerAnchor: Alignment.bottomCenter,
            offset: const Offset(0, -10),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.7, end: 1.0),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              builder: (context, value, child) {
                return Transform.translate(
                  offset: Offset(0, (1 - value) * 10),
                  child: Transform.scale(
                    scale: value,
                    alignment: Alignment.bottomCenter,
                    child: child,
                  ),
                );
              },
              child: _speakerSwitch(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _speakerSwitch() {
    return Container(
      padding: const EdgeInsets.all(5),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(30),
        border: Border.all(color: Color(0x1FFFFFFF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          _speakerSwitchItem(
            icon: FluentIcons.speakers,
            active: _speaker,
            onTap: _speaker
                ? null
                : () {
                    _hideSpeakerMenu();
                    _toggleSpeaker();
                  },
          ),
          const SizedBox(width: 4),
          _speakerSwitchItem(
            icon: FluentIcons.phone,
            active: !_speaker,
            onTap: !_speaker
                ? null
                : () {
                    _hideSpeakerMenu();
                    _toggleSpeaker();
                  },
          ),
        ],
      ),
    );
  }

  Widget _speakerSwitchItem({
    required IconData icon,
    required bool active,
    required VoidCallback? onTap,
  }) {
    return Button(
      onPressed: onTap,
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(
            active ? _accent : Colors.transparent),
        shape: const WidgetStatePropertyAll(CircleBorder()),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      child: SizedBox(
        width: 44,
        height: 44,
        child: Icon(
          icon,
          color: active ? Colors.white : Color(0x8AFFFFFF),
          size: 22,
        ),
      ),
    );
  }

  // ----------------------------------------------------------- end overlay

  void _showEndMenu() {
    _hideSpeakerMenu();
    _endOverlay?.remove();
    _endOverlay = null;
    if (!mounted) return;
    _endOverlay = OverlayEntry(
      builder: (context) => _buildEndOverlay(context),
    );
    Overlay.of(context).insert(_endOverlay!);
    setState(() => _endMenuVisible = true);
  }

  void _hideEndMenu() {
    _endOverlay?.remove();
    _endOverlay = null;
    if (mounted && _endMenuVisible) {
      setState(() => _endMenuVisible = false);
    }
  }

  Widget _buildEndOverlay(BuildContext context) {
    return SizedBox.expand(
      child: Stack(
        children: [
          Positioned.fill(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _hideEndMenu,
              child: const SizedBox.expand(),
            ),
          ),
          CompositedTransformFollower(
            link: _endLink,
            showWhenUnlinked: false,
            targetAnchor: Alignment.topRight,
            followerAnchor: Alignment.bottomRight,
            offset: const Offset(0, -10),
            child: TweenAnimationBuilder<double>(
              tween: Tween(begin: 0.7, end: 1.0),
              duration: const Duration(milliseconds: 180),
              curve: Curves.easeOutBack,
              builder: (context, value, child) {
                return Transform.translate(
                  offset: Offset(0, (1 - value) * 10),
                  child: Transform.scale(
                    scale: value,
                    alignment: Alignment.bottomRight,
                    child: child,
                  ),
                );
              },
              child: _endMenuCard(),
            ),
          ),
        ],
      ),
    );
  }

  Widget _endMenuCard() {
    return Container(
      width: 236,
      padding: const EdgeInsets.all(6),
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: Color(0x1FFFFFFF)),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.45),
            blurRadius: 18,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          _endMenuItem(
            icon: FluentIcons.decline_call,
            title: UiText.t(context, 'Akhiri panggilan'),
            subtitle: UiText.t(context, 'Tutup panggilan untuk Anda'),
            onTap: () {
              _hideEndMenu();
              _hangUp();
            },
          ),
          const SizedBox(height: 2),
          _endMenuItem(
            icon: FluentIcons.chevron_down,
            title: UiText.t(context, 'Perkecil'),
            subtitle:
                UiText.t(context, 'Panggilan tetap berjalan di jendela kecil'),
            danger: false,
            onTap: () {
              _hideEndMenu();
              _minimizeCall();
            },
          ),
        ],
      ),
    );
  }

  Widget _endMenuItem({
    required IconData icon,
    required String title,
    required String subtitle,
    required VoidCallback onTap,
    bool danger = true,
  }) {
    final color = danger ? _danger : Color(0xB3FFFFFF);
    return Button(
      onPressed: onTap,
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
        child: Row(
          children: [
            Icon(icon, color: color, size: 22),
            const SizedBox(width: 10),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    title,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    subtitle,
                    style: const TextStyle(
                      color: Color(0x8AFFFFFF),
                      fontSize: 11,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  // ------------------------------------------------------------ more sheet

  Future<void> _toggleRecording() async {
    final callId = widget.callId;
    if (callId == null || _recordingBusy) return;
    setState(() => _recordingBusy = true);
    try {
      final api = context.read<AuthStore>().api;
      if (_recording) {
        await api.post('calls/$callId/recording/stop', const {});
        if (!mounted) return;
        setState(() => _recording = false);
        showAppToast(
          context,
          UiText.t(context, 'Perekaman dihentikan, file sedang diproses.'),
        );
      } else {
        await api.post('calls/$callId/recording/start', const {});
        if (!mounted) return;
        setState(() => _recording = true);
        showAppToast(context, UiText.t(context, 'Perekaman dimulai.'));
      }
    } catch (error) {
      if (mounted) {
        showAppToast(
          context,
          UiText.t(context, 'Perekam panggilan belum tersedia di server.'),
          error: true,
        );
      }
    } finally {
      if (mounted) setState(() => _recordingBusy = false);
    }
  }

  void _showMoreMenu() {
    _showControls();
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        return Container(
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Color(0x3DFFFFFF),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 8),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 2),
                  child: Align(
                    alignment: Alignment.centerLeft,
                    child: Text(
                      UiText.t(sheetContext, 'Reaksi'),
                      style: const TextStyle(
                        color: Color(0x8AFFFFFF),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      for (final item in _reactionItems)
                        Button(
                          onPressed: () {
                            Navigator.pop(sheetContext);
                            _sendReaction(item.$1);
                          },
                          style: ButtonStyle(
                            backgroundColor:
                                const WidgetStatePropertyAll(Colors.transparent),
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 3, vertical: 4),
                            ),
                          ),
                          child: Text(
                            item.$2,
                            style: const TextStyle(fontSize: 26),
                          ),
                        ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Divider(
                    style: DividerThemeData(
                      thickness: 0.5,
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                ),
                ListTile(
                  leading: Icon(
                    _layout == _CallLayout.grid
                        ? FluentIcons.completed
                        : FluentIcons.grid_view_small,
                    color:
                        _layout == _CallLayout.grid ? _accent : Color(0xB3FFFFFF),
                  ),
                  title: Text(
                    UiText.t(sheetContext, 'Mode grid'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    UiText.t(sheetContext, 'Semua kamera berukuran sama'),
                    style: const TextStyle(color: Color(0x8AFFFFFF), fontSize: 11),
                  ),
                  onPressed: () {
                    setState(() {
                      _layout = _layout == _CallLayout.grid
                          ? _CallLayout.auto
                          : _CallLayout.grid;
                      _pinnedOwner = null;
                    });
                    Navigator.pop(sheetContext);
                  },
                ),
                ListTile(
                  leading: Icon(
                    _layout == _CallLayout.spotlight
                        ? FluentIcons.completed
                        : FluentIcons.highlight,
                    color: _layout == _CallLayout.spotlight
                        ? _accent
                        : Color(0xB3FFFFFF),
                  ),
                  title: Text(
                    UiText.t(sheetContext, 'Spotlight pembicara'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  subtitle: Text(
                    UiText.t(sheetContext,
                        'Sorot pembicara aktif, peserta lain di bawah'),
                    style: const TextStyle(color: Color(0x8AFFFFFF), fontSize: 11),
                  ),
                  onPressed: () {
                    setState(() {
                      _layout = _layout == _CallLayout.spotlight
                          ? _CallLayout.auto
                          : _CallLayout.spotlight;
                      _pinnedOwner = null;
                    });
                    Navigator.pop(sheetContext);
                  },
                ),
                ListTile(
                  leading: Icon(
                    _screenSharing
                        ? FluentIcons.stop_solid
                        : FluentIcons.screen_cast,
                    color: _screenSharing ? _accent : Color(0xB3FFFFFF),
                  ),
                  title: Text(
                    UiText.t(
                      sheetContext,
                      _screenSharing
                          ? 'Berhenti berbagi layar'
                          : 'Bagikan layar',
                    ),
                    style: const TextStyle(color: Colors.white),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _toggleScreenShare();
                  },
                ),
                ListTile(
                  leading:
                      const Icon(FluentIcons.camera, color: Color(0xB3FFFFFF)),
                  title: Text(
                    UiText.t(sheetContext, 'Ganti kamera'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _flipCamera();
                  },
                ),
                if (widget.callId != null)
                  ListTile(
                    leading: Icon(
                      _recording
                          ? FluentIcons.stop_solid
                          : FluentIcons.record2,
                      color: _recording ? _danger : Color(0xB3FFFFFF),
                    ),
                    title: Text(
                      UiText.t(
                        sheetContext,
                        _recording ? 'Hentikan rekaman' : 'Rekam panggilan',
                      ),
                      style: const TextStyle(color: Colors.white),
                    ),
                    subtitle: Text(
                      UiText.t(
                        sheetContext,
                        _recording
                            ? 'Rekaman sedang berjalan'
                            : 'Rekam audio panggilan di server',
                      ),
                      style: const TextStyle(
                          color: Color(0x8AFFFFFF), fontSize: 11),
                    ),
                    onPressed: _recordingBusy
                        ? null
                        : () {
                            Navigator.pop(sheetContext);
                            _toggleRecording();
                          },
                  ),
                ListTile(
                  leading: const Icon(
                    FluentIcons.people,
                    color: Color(0xB3FFFFFF),
                  ),
                  title: Text(
                    UiText.t(sheetContext, 'Peserta'),
                    style: const TextStyle(color: Colors.white),
                  ),
                  onPressed: () {
                    Navigator.pop(sheetContext);
                    _showParticipants();
                  },
                ),
                const SizedBox(height: 8),
              ],
            ),
          ),
        ),
        );
      },
    );
  }

  // ------------------------------------------------------- participants

  void _showParticipants() {
    _showControls();
    showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final peers = _remoteViews;
        final names = _peerNames;
        return Container(
          decoration: BoxDecoration(
            color: _surface,
            borderRadius: const BorderRadius.vertical(top: Radius.circular(8)),
          ),
          clipBehavior: Clip.antiAlias,
          child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Color(0x3DFFFFFF),
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      UiText.t(
                        sheetContext,
                        'Peserta ({0})',
                        ['${names.length + 1}'],
                      ),
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(FluentIcons.cancel, color: Color(0xB3FFFFFF)),
                    ),
                  ],
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      _participantRow(
                        name: UiText.t(sheetContext, 'Anda'),
                        audioMuted: _muted,
                        videoMuted: _cameraOff,
                      ),
                      for (final view in peers)
                        _participantRow(
                          name: view.name,
                          audioMuted: view.audioMuted,
                          videoMuted: view.videoMuted,
                        ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        );
      },
    );
  }

  Widget _participantRow({
    required String name,
    required bool audioMuted,
    required bool videoMuted,
  }) {
    return ListTile(
      contentPadding: EdgeInsets.zero,
      leading: _initialsAvatar(_initials(name), 20),
      title: Text(
        name,
        style: const TextStyle(
          color: Colors.white,
          fontWeight: FontWeight.w600,
        ),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            audioMuted ? FluentIcons.mic_off : FluentIcons.microphone,
            color: audioMuted ? _danger : Color(0x8AFFFFFF),
            size: 18,
          ),
          const SizedBox(width: 12),
          Icon(
            videoMuted ? FluentIcons.video_off : FluentIcons.video,
            color: videoMuted ? _danger : Color(0x8AFFFFFF),
            size: 18,
          ),
        ],
      ),
    );
  }
}

/// Floating emoji that rises and fades above the control dock.
class _ReactionBubble extends StatefulWidget {
  const _ReactionBubble({super.key, required this.emoji, required this.sender});

  final String emoji;
  final String sender;

  @override
  State<_ReactionBubble> createState() => _ReactionBubbleState();
}

class _ReactionBubbleState extends State<_ReactionBubble>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2500),
  )..forward();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final progress = _controller.value;
        final opacity = progress < 0.15
            ? progress / 0.15
            : progress > 0.7
                ? (1 - progress) / 0.3
                : 1.0;
        return Opacity(
          opacity: opacity.clamp(0.0, 1.0),
          child: Transform.translate(
            offset: Offset(0, -30 * progress),
            child: child,
          ),
        );
      },
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.6),
          borderRadius: BorderRadius.circular(20),
          border: Border.all(color: Color(0x1FFFFFFF)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(widget.emoji, style: const TextStyle(fontSize: 20)),
            const SizedBox(width: 6),
            Text(
              widget.sender,
              style: const TextStyle(color: Colors.white, fontSize: 11),
            ),
          ],
        ),
      ),
    );
  }
}
