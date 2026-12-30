import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';
import 'package:livekit_client/livekit_client.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../services/live_guest_room.dart';
import '../../state/auth_store.dart';
import 'live_guest_tiles.dart';
import 'live_widgets.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Dedicated video screen shown to an approved guest who joined a live.
/// The host stream stays full-screen (WHEP) while the guest publishes their
/// own camera through LiveKit, with mic/camera controls and a leave button.
class LiveGuestScreen extends StatefulWidget {
  const LiveGuestScreen({
    super.key,
    required this.liveId,
    required this.live,
    required this.room,
    required this.onLeave,
  });

  final int liveId;
  final Map<String, dynamic>? live;
  final LiveGuestRoom room;
  final Future<void> Function() onLeave;

  @override
  State<LiveGuestScreen> createState() => _LiveGuestScreenState();
}

class _LiveGuestScreenState extends State<LiveGuestScreen> {
  final RTCVideoRenderer _hostRenderer = RTCVideoRenderer();
  RTCPeerConnection? _pc;
  bool _rendererReady = false;
  bool _hostReady = false;
  bool _connecting = false;
  bool _disposed = false;
  bool _leaving = false;
  Timer? _retryTimer;
  Timer? _pollTimer;

  @override
  void initState() {
    super.initState();
    widget.room.addListener(_stopHostIfLiveKit);
    unawaited(_connectHost());
    _pollTimer = Timer.periodic(const Duration(seconds: 3), (_) {
      unawaited(_pollLive());
    });
  }

  void _stopHostIfLiveKit() {
    if (widget.room.hostVideo == null) return;
    _retryTimer?.cancel();
    final pc = _pc;
    _pc = null;
    if (pc != null) {
      unawaited(() async {
        try {
          await pc.close();
        } catch (_) {}
        try {
          await pc.dispose();
        } catch (_) {}
      }());
    }
  }

  @override
  void dispose() {
    widget.room.removeListener(_stopHostIfLiveKit);
    _disposed = true;
    _retryTimer?.cancel();
    _pollTimer?.cancel();
    final pc = _pc;
    _pc = null;
    unawaited(() async {
      if (pc != null) {
        try {
          await pc.close();
        } catch (_) {}
        try {
          await pc.dispose();
        } catch (_) {}
      }
      try {
        await _hostRenderer.dispose();
      } catch (_) {}
    }());
    super.dispose();
  }

  Future<void> _pollLive() async {
    if (_disposed || _leaving) return;
    try {
      final data = await context.read<AuthStore>().api.get(
            'live/${widget.liveId}',
          );
      if (_disposed) return;
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh != null && '${fresh['status']}' != 'live') {
        await _leave();
      }
    } catch (_) {}
  }

  Future<void> _connectHost() async {
    if (_disposed || _connecting || _hostReady) return;
    if (widget.room.hostVideo != null) return;
    _connecting = true;
    _retryTimer?.cancel();
    try {
      if (!_rendererReady) {
        await _hostRenderer.initialize();
        _rendererReady = true;
      }
      final pc = await createPeerConnection({
        'sdpSemantics': 'unified-plan',
        'bundlePolicy': 'max-bundle',
        'rtcpMuxPolicy': 'require',
        'iceServers': <Map<String, dynamic>>[],
      }, <String, dynamic>{});
      if (_disposed) {
        unawaited(pc.close());
        return;
      }
      _pc = pc;
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeVideo,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      await pc.addTransceiver(
        kind: RTCRtpMediaType.RTCRtpMediaTypeAudio,
        init: RTCRtpTransceiverInit(direction: TransceiverDirection.RecvOnly),
      );
      final gathering = Completer<void>();
      pc.onIceGatheringState = (state) {
        if (state == RTCIceGatheringState.RTCIceGatheringStateComplete &&
            !gathering.isCompleted) {
          gathering.complete();
        }
      };
      pc.onTrack = (event) {
        if (_disposed || _pc != pc) return;
        if (event.track.kind == 'video') {
          if (event.streams.isNotEmpty) {
            try {
              _hostRenderer.srcObject = event.streams.first;
            } catch (_) {}
          }
          _retryTimer?.cancel();
          if (!_hostReady && mounted) {
            setState(() => _hostReady = true);
          }
        }
      };
      final offer = await pc.createOffer({
        'offerToReceiveAudio': true,
        'offerToReceiveVideo': true,
      });
      await pc.setLocalDescription(offer);
      try {
        await gathering.future.timeout(const Duration(seconds: 3));
      } catch (_) {}
      await Future<void>.delayed(const Duration(milliseconds: 120));
      if (_disposed || !mounted || _pc != pc) return;
      final local = await pc.getLocalDescription();
      final sdp = local?.sdp ?? offer.sdp ?? '';
      if (sdp.isEmpty) throw Exception('empty offer');
      final answer = await context.read<AuthStore>().api.postSdp(
            'live/${widget.liveId}/whep',
            sdp,
          );
      if (_disposed || !mounted || _pc != pc) return;
      await pc.setRemoteDescription(RTCSessionDescription(answer, 'answer'));
    } catch (_) {
      if (_disposed || !mounted) return;
      final pc = _pc;
      _pc = null;
      if (pc != null) {
        try {
          await pc.close();
        } catch (_) {}
      }
      _retryTimer = Timer(const Duration(seconds: 3), () {
        if (!_disposed) unawaited(_connectHost());
      });
    } finally {
      _connecting = false;
    }
  }

  Future<void> _leave() async {
    if (_leaving) return;
    _leaving = true;
    try {
      await widget.onLeave();
    } catch (_) {}
    if (mounted && Navigator.of(context).canPop()) {
      Navigator.of(context).pop();
    }
  }

  Widget _control({
    required IconData icon,
    required String tooltip,
    required VoidCallback onTap,
    Color? background,
    Color? color,
  }) {
    return Tooltip(
      message: tooltip,
      child: Button(
        onPressed: onTap,
        style: ButtonStyle(
          backgroundColor: WidgetStatePropertyAll(
            background ?? Colors.black.withValues(alpha: 0.56),
          ),
          shape: const WidgetStatePropertyAll(CircleBorder()),
          padding: const WidgetStatePropertyAll(EdgeInsets.zero),
        ),
        child: SizedBox(
          width: 52,
          height: 52,
          child: Icon(icon, color: color ?? Colors.white, size: 24),
        ),
      ),
    );
  }

  Widget _localPreview(
    LiveGuestRoom room, {
    required double width,
    required double height,
  }) {
    final track = room.localVideo;
    final showTrack = track != null && room.cameraOn;
    return ClipRRect(
      borderRadius: BorderRadius.circular(14),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            Container(
              color: Color(0xFF1F2937),
              alignment: Alignment.center,
              child: Icon(
                showTrack ? FluentIcons.people : FluentIcons.video_off,
                color: Color(0x8AFFFFFF),
                size: (width * 0.28).clamp(22.0, 34.0),
              ),
            ),
            if (showTrack)
              MirrorVideoFill(
                blur: 12,
                background: VideoTrackRenderer(
                  track,
                  fit: VideoViewFit.cover,
                  mirrorMode: VideoViewMirrorMode.mirror,
                ),
                foreground: RepaintBoundary(
                  child: VideoTrackRenderer(
                    track,
                    fit: VideoViewFit.contain,
                    mirrorMode: VideoViewMirrorMode.mirror,
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(6, 10, 6, 5),
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    begin: Alignment.topCenter,
                    end: Alignment.bottomCenter,
                    colors: [
                      Colors.transparent,
                      Colors.black.withValues(alpha: 0.78),
                    ],
                  ),
                ),
                child: Text(
                  UiText.t(context, 'Kamu'),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: Colors.white,
                    fontSize: width < 90 ? 9.5 : 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _topBar(BuildContext context, Map<String, dynamic> live) {
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : const <String, dynamic>{};
    final hostName = '${host['display_name'] ?? ''}'.trim();
    final title = '${live['title'] ?? ''}'.trim();
    final mediaPad = MediaQuery.paddingOf(context);
    final topPad = mediaPad.top;
    return Container(
      padding: EdgeInsets.fromLTRB(
        4 + mediaPad.left,
        topPad + 4,
        12 + mediaPad.right,
        16,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.black.withValues(alpha: 0.78),
            Colors.transparent,
          ],
        ),
      ),
      child: Row(
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(8, 0, 4, 0),
            child: Tooltip(
              message: UiText.t(context, 'Kembali'),
              child: IconButton(
                onPressed: () => Navigator.of(context).maybePop(),
                icon: const Icon(FluentIcons.back, color: Colors.white),
              ),
            ),
          ),
          const LiveBadge(compact: true),
          const SizedBox(width: 7),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  hostName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 13.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
                if (title.isNotEmpty)
                  Text(
                    title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      color: Color(0xB3FFFFFF),
                      fontSize: 11.5,
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _controlsArea(BuildContext context, LiveGuestRoom room) {
    final micOn = room.micOn;
    final camOn = room.cameraOn;
    final mediaPad = MediaQuery.paddingOf(context);
    return Container(
      padding: EdgeInsets.fromLTRB(
        12 + mediaPad.left,
        22,
        12 + mediaPad.right,
        12,
      ),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.82),
          ],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            _control(
              icon: micOn ? FluentIcons.microphone : FluentIcons.mic_off,
              tooltip: UiText.t(context, micOn ? 'Bisu mic' : 'Aktifkan mic'),
              onTap: () => room.toggleMic(),
            ),
            const SizedBox(width: 18),
            _control(
              icon: camOn ? FluentIcons.video : FluentIcons.video_off,
              tooltip: UiText.t(
                context,
                camOn ? 'Matikan kamera' : 'Nyalakan kamera',
              ),
              onTap: () => room.toggleCamera(),
            ),
            const SizedBox(width: 18),
            _control(
              icon: FluentIcons.decline_call,
              tooltip: UiText.t(context, 'Keluar'),
              background: context.sekitar.dangerOverlay.withValues(alpha: 0.9),
              onTap: _leave,
            ),
          ],
        ),
      ),
    );
  }

  Widget _stage(
    BuildContext context,
    LiveGuestRoom room,
    Map<String, dynamic> live, {
    required bool overlayParticipants,
  }) {
    final size = MediaQuery.sizeOf(context);
    final bottomPad = MediaQuery.paddingOf(context).bottom;
    final controlBarHeight = 86.0 + bottomPad;
    final localW = (size.width * 0.27).clamp(84.0, 112.0);
    final localH = localW * 4 / 3;
    final usableW = size.width - 24 - localW - 12 - 6;
    final tileW = (usableW / 2).clamp(62.0, 100.0);
    final tileH = tileW * 1.33;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (room.hostVideo != null)
          Stack(
            fit: StackFit.expand,
            children: [
              Positioned.fill(
                child: ClipRect(
                  child: Transform.scale(
                    scale: 1.15,
                    child: Opacity(
                      opacity: 0.4,
                      child: RepaintBoundary(
                        child: VideoTrackRenderer(
                          room.hostVideo!,
                          fit: VideoViewFit.cover,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned.fill(
                child: ColoredBox(
                  color: Colors.black.withValues(alpha: 0.42),
                ),
              ),
              Positioned.fill(
                child: RepaintBoundary(
                  child: VideoTrackRenderer(
                    room.hostVideo!,
                    fit: VideoViewFit.contain,
                  ),
                ),
              ),
            ],
          )
        else if (_hostReady)
          LiveVideoStage(
            blurred: true,
            foreground: RTCVideoView(
              _hostRenderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitContain,
            ),
            background: RTCVideoView(
              _hostRenderer,
              objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
            ),
          )
        else
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const ProgressRing(activeColor: Colors.white),
                const SizedBox(height: 10),
                Text(
                  UiText.t(context, 'Menghubungkan siaran…'),
                  style: const TextStyle(
                    color: Color(0xB3FFFFFF),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: _topBar(context, live),
        ),
        if (overlayParticipants) ...[
          if (room.videos.isNotEmpty)
            Positioned(
              left: 12,
              right: localW + 32,
              bottom: controlBarHeight + 8,
              child: Align(
                alignment: Alignment.bottomLeft,
                child: LiveGuestTiles(
                  room: room,
                  showLocal: false,
                  width: tileW,
                  height: tileH,
                ),
              ),
            ),
          Positioned(
            right: 12,
            bottom: controlBarHeight + 8,
            child: _localPreview(room, width: localW, height: localH),
          ),
        ],
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: _controlsArea(context, room),
        ),
      ],
    );
  }

  Widget _participantsPanel(
    BuildContext context,
    LiveGuestRoom room,
    double panelWidth,
  ) {
    final tileW = ((panelWidth - 20 - 8) / 2).clamp(78.0, 120.0);
    final tileH = tileW * 1.33;
    final count = 1 + room.videos.length;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 12, 6),
          child: Row(
            children: [
              const Icon(FluentIcons.people, size: 17, color: Color(0xB3FFFFFF)),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  '${UiText.t(context, 'Peserta')} · $count',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ),
            ],
          ),
        ),
        const Divider(style: DividerThemeData(thickness: 1, decoration: BoxDecoration(color: Color(0x1FFFFFFF)))),
        Expanded(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(10),
            child: LiveGuestTiles(
              room: room,
              showLocal: true,
              width: tileW,
              height: tileH,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final live = widget.live ?? const <String, dynamic>{};
    return ListenableBuilder(
      listenable: widget.room,
      builder: (context, _) {
        final room = widget.room;
        final size = MediaQuery.sizeOf(context);
        final wide = size.width >= 700;
        if (wide) {
          final panelWidth =
              size.width >= 1100 ? 320.0 : (size.width >= 840 ? 280.0 : 220.0);
          return AppScaffold(
            backgroundColor: Colors.black,
            body: Row(
              children: [
                Expanded(
                  child: _stage(
                    context,
                    room,
                    live,
                    overlayParticipants: false,
                  ),
                ),
                Container(
                  width: panelWidth,
                  decoration: BoxDecoration(
                    color: Color(0xFF0B0D12),
                    border: Border(
                      left: BorderSide(
                        color: Colors.white.withValues(alpha: 0.08),
                      ),
                    ),
                  ),
                  child: SafeArea(
                    left: false,
                    child: _participantsPanel(context, room, panelWidth),
                  ),
                ),
              ],
            ),
          );
        }
        return AppScaffold(
          backgroundColor: Colors.black,
          body: _stage(context, room, live, overlayParticipants: true),
        );
      },
    );
  }
}
