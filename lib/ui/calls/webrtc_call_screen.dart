import 'dart:async';
import 'dart:ui' show FontFeature;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../../services/call_service.dart';
import '../../services/jitsi/jitsi_call_client.dart';

/// Custom in-call screen backed by flutter_webrtc + Jitsi XMPP signaling.
///
/// Layout and controls follow the InfinityOne Flutter call UI: full-screen
/// stage with a draggable picture-in-picture preview, auto-hiding top bar and
/// control dock, speaker/end popups, participants sheet and call diagnostics.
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
  final int? callId;
  final VoidCallback? onConnected;
  final void Function(String stage, String payload)? onDebug;

  @override
  State<WebrtcCallScreen> createState() => _WebrtcCallScreenState();
}

class _WebrtcCallScreenState extends State<WebrtcCallScreen> {
  static const Color _surface = Color(0xFF111214);
  static const Color _surfaceHigh = Color(0xFF1E1F22);
  static const Color _accent = Color(0xFF4C8DFF);
  static const Color _danger = Color(0xFFE5484D);
  static const Color _success = Color(0xFF44D483);

  late final JitsiCallClient _client;
  bool _connected = false;
  bool _closing = false;
  String? _error;
  bool _muted = false;
  bool _cameraOff = true;
  bool _speaker = true;

  bool _controlsVisible = true;
  Timer? _hideTimer;
  Timer? _tooltipTimer;
  String? _tooltip;

  bool _swapped = false;
  bool _showStats = false;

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
    _cameraOff = !widget.video;
    _client = JitsiCallClient(
      serverUrl: widget.serverUrl,
      host: widget.host,
      xmppDomain: widget.xmppDomain,
      room: widget.room,
      token: widget.token,
      displayName: widget.displayName,
      startWithVideo: widget.video,
      onDebug: widget.onDebug,
      onUpdate: () {
        if (!mounted) return;
        setState(() {
          _connected = _client.connected;
          _error = _client.error;
          _muted = _client.audioMuted;
          _cameraOff = _client.videoMuted;
          _speaker = _client.speakerOn;
        });
      },
      onConnected: () {
        if (!mounted) return;
        setState(() {
          _connected = true;
          _error = null;
        });
        _startHideTimer();
        widget.onConnected?.call();
      },
      onEnded: () {
        if (!mounted || _closing) return;
        _closing = true;
        Navigator.of(context).pop(true);
      },
      onFailed: (message) {
        if (!mounted) return;
        setState(() => _error = message);
        // Give the user a brief moment, then leave the call screen.
        Future.delayed(const Duration(milliseconds: 5000), () async {
          if (!mounted || _closing || _connected) return;
          _closing = true;
          await _client.hangUp();
          if (mounted) Navigator.of(context).pop(false);
        });
      },
    );
    CallService.instance.endSignal.addListener(_onRemoteEnd);
    _client.connect();
    _startHideTimer();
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
    _closing = true;
    _client.hangUp();
    Navigator.of(context).pop(true);
  }

  @override
  void dispose() {
    _hideTimer?.cancel();
    _tooltipTimer?.cancel();
    _speakerOverlay?.remove();
    _speakerOverlay = null;
    _endOverlay?.remove();
    _endOverlay = null;
    CallService.instance.endSignal.removeListener(_onRemoteEnd);
    _client.hangUp();
    super.dispose();
  }

  // ---------------------------------------------------------------- actions

  Future<void> _hangUp() async {
    if (_closing) return;
    _closing = true;
    await _client.hangUp();
    if (mounted) Navigator.of(context).pop(_connected);
  }

  Future<void> _confirmClose() async {
    final result = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: _surfaceHigh,
        title: const Text(
          'Tutup panggilan?',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: const Text(
          'Panggilan tetap berjalan. Pilih "Akhiri" pada menu merah untuk '
          'menutup panggilan.',
          style: TextStyle(color: Colors.white70, fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Batal'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Tutup layar'),
          ),
        ],
      ),
    );
    if (result == true) {
      _closing = true;
      await _client.hangUp();
      if (mounted) Navigator.of(context).pop(_connected);
    }
  }

  void _showControls() {
    if (!_controlsVisible && mounted) {
      setState(() => _controlsVisible = true);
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
    _showTooltip(_muted ? 'Mikrofon dimatikan' : 'Mikrofon aktif');
  }

  Future<void> _toggleCamera() async {
    _showControls();
    await _client.toggleVideo();
    if (!mounted) return;
    setState(() => _cameraOff = _client.videoMuted);
    _showTooltip(_cameraOff ? 'Kamera dimatikan' : 'Kamera aktif');
  }

  Future<void> _flipCamera() async {
    _showControls();
    await _client.switchCamera();
  }

  Future<void> _toggleSpeaker() async {
    _showControls();
    await _client.toggleSpeaker();
    if (!mounted) return;
    setState(() => _speaker = _client.speakerOn);
  }

  void _toggleSwap() {
    _showControls();
    setState(() => _swapped = !_swapped);
  }

  // ----------------------------------------------------------------- layout

  double get _safeTop {
    final media = MediaQuery.of(context);
    return media.viewPadding.top > media.padding.top
        ? media.viewPadding.top
        : media.padding.top;
  }

  double _dockOffset(BuildContext context) =>
      MediaQuery.of(context).padding.bottom + 118;

  Size get _pipSize {
    final media = MediaQuery.of(context);
    final portrait = media.size.height >= media.size.width;
    return portrait ? const Size(116, 158) : const Size(150, 108);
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

  String get _peerName {
    final names = _peerNames;
    return names.isEmpty ? widget.title : names.first;
  }

  List<String> get _peerNames => _client.participants
      .where(
          (p) => p.nickName.trim().isNotEmpty && p.nickName.trim() != 'focus')
      .map((p) => p.nickName.trim())
      .toSet()
      .toList();

  String _initials(String name) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '?';
    return cleaned.characters.first.toUpperCase();
  }

  // ------------------------------------------------------------------ build

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _confirmClose();
      },
      child: Scaffold(
        backgroundColor: Colors.black,
        body: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: _showControls,
          child: Stack(
            children: [
              Positioned.fill(child: RepaintBoundary(child: _buildStage())),
              _buildTopBar(context),
              _buildStatusOverlays(context),
              _buildControlDock(context),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildStage() {
    final remotes = _client.activeVideoRenderers;
    if (!_client.connected && !_connected) {
      return _buildConnecting();
    }
    if (remotes.isEmpty) {
      if (_peerNames.isEmpty) return _buildAlone();
      return _buildVoiceStage();
    }
    if (remotes.length == 1) return _buildOneToOne(remotes.first);
    return _buildGrid(remotes);
  }

  Widget _localCameraBackdrop() {
    if (_cameraOff || _client.localRenderer.srcObject == null) {
      return const ColoredBox(color: Color(0xFF0A0B0D));
    }
    return RTCVideoView(
      _client.localRenderer,
      objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
      mirror: true,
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
              child: CircularProgressIndicator(
                color: Colors.white70,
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
            const Text(
              'Menghubungkan panggilan…',
              style: TextStyle(color: Colors.white70, fontSize: 14),
            ),
            if (_client.stage.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                _client.stage,
                textAlign: TextAlign.center,
                style: const TextStyle(color: Colors.white38, fontSize: 12),
              ),
            ],
            if (_error != null) ...[
              const SizedBox(height: 14),
              GestureDetector(
                onTap: _showDiagnostics,
                child: _pill(
                  icon: Icons.error_outline,
                  color: _danger,
                  text: _error!,
                ),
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
                icon: Icons.groups_2_outlined,
                color: Colors.white70,
                text: 'Menunggu peserta lain bergabung',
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
              Icons.groups_2_outlined,
              size: 64,
              color: Colors.white70,
            ),
            const SizedBox(height: 16),
          ],
          const Text(
            'Anda satu-satunya di sini',
            textAlign: TextAlign.center,
            style: TextStyle(
              color: Colors.white,
              fontSize: 18,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          const Text(
            'Tunggu peserta lain bergabung ke panggilan ini.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white70, fontSize: 13),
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
              _initialsAvatar(_initials(_peerName), 52),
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
              const Text(
                'Kamera peserta tidak aktif',
                style: TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ],
          ),
        ),
        Positioned(
          right: 12,
          bottom: _dockOffset(context) + 12,
          child: _pipTile(
            size: _pipSize,
            renderer: _client.localRenderer,
            name: 'Anda',
            videoMuted: _cameraOff,
            audioMuted: _muted,
            isSelf: true,
            showFlip: _controlsVisible,
          ),
        ),
      ],
    );
  }

  Widget _buildOneToOne(RTCVideoRenderer remote) {
    final mainIsLocal = _swapped;
    final pipRenderer = mainIsLocal ? remote : _client.localRenderer;
    return Stack(
      children: [
        Positioned.fill(
          child: mainIsLocal
              ? _fullVideoTile(
                  renderer: _client.localRenderer,
                  name: 'Anda',
                  audioMuted: _muted,
                  videoMuted: _cameraOff,
                  isSelf: true,
                )
              : _fullVideoTile(
                  renderer: remote,
                  name: _peerName,
                  audioMuted: false,
                  videoMuted: remote.srcObject == null,
                ),
        ),
        AnimatedPositioned(
          duration:
              _pipDragging ? Duration.zero : const Duration(milliseconds: 220),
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
            onDoubleTap: _toggleSwap,
            child: _pipTile(
              size: _pipSize,
              renderer: pipRenderer,
              name: mainIsLocal ? _peerName : 'Anda',
              videoMuted: mainIsLocal ? false : _cameraOff,
              audioMuted: mainIsLocal ? false : _muted,
              isSelf: !mainIsLocal,
              showFlip: !mainIsLocal && _controlsVisible,
            ),
          ),
        ),
        Positioned(
          left: 16,
          right: 16,
          bottom: _dockOffset(context) + 4,
          child: Center(
            child: _nameChip(
              mainIsLocal ? 'Anda' : _peerName,
              mainIsLocal ? _muted : false,
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGrid(List<RTCVideoRenderer> remotes) {
    final names = _peerNames;
    return LayoutBuilder(
      builder: (context, constraints) {
        final portrait = constraints.maxHeight >= constraints.maxWidth;
        final columns = portrait ? 1 : 2;
        final tiles = <Widget>[];
        for (var i = 0; i < remotes.length; i++) {
          final name = i < names.length ? names[i] : 'Peserta ${i + 1}';
          tiles.add(
            _participantTile(
              name: name,
              renderer: remotes[i],
              audioMuted: false,
              videoMuted: remotes[i].srcObject == null,
            ),
          );
        }
        tiles.add(
          _participantTile(
            name: 'Anda',
            renderer: _client.localRenderer,
            audioMuted: _muted,
            videoMuted: _cameraOff,
            isSelf: true,
          ),
        );
        return Padding(
          padding: EdgeInsets.fromLTRB(
            12,
            _safeTop + 76,
            12,
            _dockOffset(context),
          ),
          child: GridView.count(
            crossAxisCount: columns,
            mainAxisSpacing: 8,
            crossAxisSpacing: 8,
            childAspectRatio: portrait ? 1.05 : 1.35,
            children: tiles,
          ),
        );
      },
    );
  }

  Widget _participantTile({
    required String name,
    required RTCVideoRenderer renderer,
    required bool audioMuted,
    required bool videoMuted,
    bool isSelf = false,
  }) {
    final showVideo =
        !videoMuted && renderer.srcObject != null && !(isSelf && _cameraOff);
    return Container(
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: Colors.white10),
      ),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(15),
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showVideo)
              RepaintBoundary(
                child: RTCVideoView(
                  renderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  mirror: isSelf,
                ),
              )
            else
              Center(child: _initialsAvatar(_initials(name), 34)),
            Positioned(
              left: 8,
              bottom: 8,
              right: 8,
              child: Row(
                children: [
                  Flexible(child: _nameChip(name, audioMuted)),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _fullVideoTile({
    required RTCVideoRenderer renderer,
    required String name,
    required bool audioMuted,
    required bool videoMuted,
    bool isSelf = false,
  }) {
    final showVideo = !videoMuted && renderer.srcObject != null;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onDoubleTap: _toggleSwap,
      child: ColoredBox(
        color: Colors.black,
        child: Stack(
          fit: StackFit.expand,
          children: [
            if (showVideo)
              RepaintBoundary(
                child: RTCVideoView(
                  renderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  mirror: isSelf,
                ),
              )
            else
              Center(child: _initialsAvatar(_initials(name), 48)),
          ],
        ),
      ),
    );
  }

  Widget _pipTile({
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
      duration: const Duration(milliseconds: 180),
      curve: Curves.easeOut,
      width: size.width,
      height: size.height,
      decoration: BoxDecoration(
        color: _surfaceHigh,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white24),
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
                child: RTCVideoView(
                  renderer,
                  objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                  mirror: isSelf,
                ),
              )
            else
              Center(child: _initialsAvatar(_initials(name), 26)),
            Positioned(
              left: 6,
              bottom: 6,
              child: _nameChip(name, audioMuted, compact: true),
            ),
            if (showFlip)
              Positioned(
                right: 6,
                bottom: 6,
                child: _pipActionButton(
                  icon: Icons.cameraswitch,
                  size: 34,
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
    return Material(
      color: onTap == null ? Colors.black26 : Colors.black54,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: size,
          height: size,
          child: Icon(
            icon,
            color: onTap == null ? Colors.white38 : Colors.white,
            size: size * 0.55,
          ),
        ),
      ),
    );
  }

  Widget _initialsAvatar(String initials, double radius) {
    return CircleAvatar(
      radius: radius,
      backgroundColor: _accent.withValues(alpha: 0.25),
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

  Widget _nameChip(String name, bool muted, {bool compact = false}) {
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
            muted ? Icons.mic_off : Icons.mic,
            color: muted ? _danger : Colors.white70,
            size: compact ? 10 : 13,
          ),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              name.isEmpty ? 'Peserta' : name,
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
                  icon: Icons.keyboard_arrow_down,
                  tooltip: 'Tutup layar',
                  onTap: _confirmClose,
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
                              color: Colors.white70,
                              fontSize: 12,
                              fontFeatures: [FontFeature.tabularFigures()],
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            _connected ? Icons.circle : Icons.wifi_off,
                            size: _connected ? 7 : 12,
                            color: _connected ? _success : _danger,
                          ),
                          const SizedBox(width: 4),
                          Text(
                            _connected ? 'Terhubung' : 'Menghubungkan',
                            style: TextStyle(
                              color: _connected ? Colors.white60 : _danger,
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                _topIconButton(
                  icon: Icons.people_alt_outlined,
                  tooltip: 'Peserta',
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
        child: InkResponse(
          onTap: onTap,
          radius: 26,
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
                icon: Icons.wifi_tethering,
                color: _accent,
                text: 'Menghubungkan…',
              ),
            ),
          ),
        if (_error != null)
          Positioned(
            top: top + 42,
            left: 16,
            right: 16,
            child: Center(
              child: GestureDetector(
                onTap: _showDiagnostics,
                child: _pill(
                  icon: Icons.error_outline,
                  color: _danger,
                  text: _error!,
                ),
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
                icon: Icons.info_outline,
                color: Colors.white70,
                text: _tooltip!,
              ),
            ),
          ),
        if (_showStats && _connected)
          Positioned(
            left: 12,
            top: top + (_error != null ? 126 : 84),
            child: Container(
              padding: const EdgeInsets.all(8),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: Colors.white12),
              ),
              child: Text(
                _client.debugInfo,
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10,
                  height: 1.4,
                ),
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
        border: Border.all(color: Colors.white12),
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
              child: Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  _dockButton(
                    icon: _muted ? Icons.mic_off : Icons.mic,
                    label: _muted ? 'Bisukan' : 'Mikrofon',
                    active: _muted,
                    onTap: _toggleMute,
                  ),
                  const SizedBox(width: 10),
                  CompositedTransformTarget(
                    link: _speakerLink,
                    child: _dockButton(
                      icon: _speaker ? Icons.volume_up : Icons.phone_in_talk,
                      label: _speaker ? 'Speaker' : 'Telepon',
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
                  const SizedBox(width: 10),
                  SizedBox(
                    width: 100,
                    child: Stack(
                      children: [
                        Center(
                          child: _dockButton(
                            icon: _cameraOff
                                ? Icons.videocam_off
                                : Icons.videocam,
                            label: 'Kamera',
                            active: _cameraOff,
                            onTap: _toggleCamera,
                          ),
                        ),
                        Positioned(
                          top: 0,
                          right: 0,
                          child: _pipActionButton(
                            icon: Icons.cameraswitch,
                            size: 38,
                            onTap: _cameraOff ? null : _flipCamera,
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  _dockButton(
                    icon: Icons.more_horiz,
                    label: 'Lainnya',
                    onTap: _showMoreMenu,
                  ),
                  const SizedBox(width: 10),
                  CompositedTransformTarget(
                    link: _endLink,
                    child: _dockButton(
                      icon: Icons.call_end,
                      label: 'Akhiri',
                      danger: true,
                      onTap: () {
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
    bool active = false,
    bool danger = false,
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
            Material(
              color: onTap == null
                  ? background.withValues(alpha: 0.4)
                  : background,
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: onTap,
                child: SizedBox(
                  width: 56,
                  height: 56,
                  child: Icon(icon, color: iconColor, size: 26),
                ),
              ),
            ),
            const SizedBox(height: 4),
            Text(
              label,
              style: TextStyle(
                color: onTap == null ? Colors.white38 : Colors.white70,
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
        border: Border.all(color: Colors.white12),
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
            icon: Icons.volume_up,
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
            icon: Icons.phone_in_talk,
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
    return Material(
      color: active ? _accent : Colors.transparent,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 44,
          height: 44,
          child: Icon(
            icon,
            color: active ? Colors.white : Colors.white54,
            size: 22,
          ),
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
        border: Border.all(color: Colors.white12),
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
            icon: Icons.call_end,
            title: 'Akhiri panggilan',
            subtitle: 'Tutup panggilan untuk Anda',
            onTap: () {
              _hideEndMenu();
              _hangUp();
            },
          ),
          const SizedBox(height: 2),
          _endMenuItem(
            icon: Icons.keyboard_arrow_down,
            title: 'Tutup layar',
            subtitle: 'Panggilan tetap berjalan',
            danger: false,
            onTap: () {
              _hideEndMenu();
              _confirmClose();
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
    final color = danger ? _danger : Colors.white70;
    return Material(
      color: Colors.transparent,
      borderRadius: BorderRadius.circular(12),
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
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
                        color: Colors.white54,
                        fontSize: 11,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ------------------------------------------------------------ more sheet

  void _showMoreMenu() {
    _showControls();
    showModalBottomSheet(
      context: context,
      backgroundColor: _surface,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        return SafeArea(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const SizedBox(height: 10),
              Container(
                width: 36,
                height: 4,
                decoration: BoxDecoration(
                  color: Colors.white24,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              const SizedBox(height: 8),
              ListTile(
                leading: const Icon(Icons.cameraswitch, color: Colors.white70),
                title: const Text(
                  'Ganti kamera',
                  style: TextStyle(color: Colors.white),
                ),
                subtitle: const Text(
                  'Depan / belakang',
                  style: TextStyle(color: Colors.white54, fontSize: 11),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _flipCamera();
                },
              ),
              ListTile(
                leading: const Icon(Icons.people_alt_outlined,
                    color: Colors.white70),
                title: const Text(
                  'Peserta',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showParticipants();
                },
              ),
              ListTile(
                leading: Icon(
                  _showStats ? Icons.insights : Icons.insights_outlined,
                  color: Colors.white70,
                ),
                title: Text(
                  _showStats ? 'Sembunyikan statistik' : 'Tampilkan statistik',
                  style: const TextStyle(color: Colors.white),
                ),
                onTap: () {
                  setState(() => _showStats = !_showStats);
                  Navigator.pop(sheetContext);
                },
              ),
              ListTile(
                leading: const Icon(Icons.bug_report_outlined,
                    color: Colors.white70),
                title: const Text(
                  'Diagnostik panggilan',
                  style: TextStyle(color: Colors.white),
                ),
                onTap: () {
                  Navigator.pop(sheetContext);
                  _showDiagnostics();
                },
              ),
              const SizedBox(height: 8),
            ],
          ),
        );
      },
    );
  }

  // ------------------------------------------------------- participants

  void _showParticipants() {
    _showControls();
    showModalBottomSheet(
      context: context,
      backgroundColor: _surface,
      isScrollControlled: true,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
      ),
      builder: (sheetContext) {
        final peers = _peerNames;
        return SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: Colors.white24,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
                const SizedBox(height: 14),
                Row(
                  children: [
                    Text(
                      'Peserta (${peers.length + 1})',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 17,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const Spacer(),
                    IconButton(
                      onPressed: () => Navigator.pop(sheetContext),
                      icon: const Icon(Icons.close, color: Colors.white70),
                    ),
                  ],
                ),
                Flexible(
                  child: ListView(
                    shrinkWrap: true,
                    children: [
                      _participantRow(
                        name: 'Anda',
                        audioMuted: _muted,
                        videoMuted: _cameraOff,
                      ),
                      for (final peer in peers)
                        _participantRow(
                          name: peer,
                          audioMuted: false,
                          videoMuted: _client.activeVideoRenderers.isEmpty,
                        ),
                    ],
                  ),
                ),
              ],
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
        style:
            const TextStyle(color: Colors.white, fontWeight: FontWeight.w600),
      ),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            audioMuted ? Icons.mic_off : Icons.mic,
            color: audioMuted ? _danger : Colors.white54,
            size: 18,
          ),
          const SizedBox(width: 12),
          Icon(
            videoMuted ? Icons.videocam_off : Icons.videocam,
            color: videoMuted ? _danger : Colors.white54,
            size: 18,
          ),
        ],
      ),
    );
  }

  // --------------------------------------------------------- diagnostics

  void _showDiagnostics() {
    _showControls();
    final report = [
      'Status: ${_connected ? 'terhubung' : 'menghubungkan'}',
      'Tahap: ${_client.stage}',
      if (_client.error != null) 'Error: ${_client.error}',
      '',
      _client.debugInfo,
      '',
      ..._client.diagnostics,
    ].join('\n');
    showDialog(
      context: context,
      builder: (dialogContext) => AlertDialog(
        backgroundColor: const Color(0xFF16181D),
        title: const Text(
          'Diagnostik panggilan',
          style: TextStyle(color: Colors.white, fontSize: 16),
        ),
        content: SizedBox(
          width: 420,
          child: SingleChildScrollView(
            child: SelectableText(
              report,
              style: const TextStyle(
                color: Colors.white70,
                fontSize: 11,
                height: 1.4,
              ),
            ),
          ),
        ),
        actions: [
          TextButton(
            onPressed: () async {
              await Clipboard.setData(ClipboardData(text: report));
              if (dialogContext.mounted) {
                Navigator.of(dialogContext).pop();
                _showTooltip('Diagnostik disalin');
              }
            },
            child: const Text('Salin'),
          ),
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Tutup'),
          ),
        ],
      ),
    );
  }
}
