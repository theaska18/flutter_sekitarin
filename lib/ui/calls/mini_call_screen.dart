import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

import '../widgets/account_avatar.dart';

import '../../services/call_service.dart';
import '../../services/call_session.dart';
import '../theme.dart';

/// Small floating call window shown over the rest of the app after the call
/// screen is minimised (InfinityOne style). Tap to expand, drag to move.
class MiniCallScreen extends StatefulWidget {
  const MiniCallScreen({super.key});

  @override
  State<MiniCallScreen> createState() => _MiniCallScreenState();
}

class _MiniCallScreenState extends State<MiniCallScreen> {
  static const Color _surface = Color(0xFF111214);
  static const Color _surfaceHigh = Color(0xFF1E1F22);
  Color get _danger => context.sekitar.danger;
  Color get _accent => context.sekitar.info;

  final CallSession _session = CallSession.instance;

  Offset? _position;
  bool _dragging = false;

  @override
  void initState() {
    super.initState();
    _session.addListener(_onSession);
  }

  @override
  void dispose() {
    _session.removeListener(_onSession);
    super.dispose();
  }

  void _onSession() {
    if (!mounted || _session.client == null) return;
    setState(() {});
  }

  Size get _size {
    final media = MediaQuery.of(context);
    final portrait = media.size.height >= media.size.width;
    return portrait ? const Size(168, 232) : const Size(238, 166);
  }

  Offset _defaultPosition() {
    final media = MediaQuery.of(context);
    final size = _size;
    return Offset(
      media.size.width - size.width - 12,
      MediaQuery.of(context).padding.top + 72,
    );
  }

  Offset _clamp(Offset value) {
    final media = MediaQuery.of(context);
    final size = _size;
    final minY = MediaQuery.of(context).padding.top + 8;
    final maxY = media.size.height -
        size.height -
        MediaQuery.of(context).padding.bottom -
        96;
    return Offset(
      value.dx.clamp(8.0, media.size.width - size.width - 8),
      value.dy.clamp(minY, maxY < minY ? minY : maxY),
    );
  }

  String get _peerName {
    final names = _session.client?.participants
            .where((p) =>
                p.nickName.trim().isNotEmpty && p.nickName.trim() != 'focus')
            .map((p) => p.nickName.trim())
            .toSet()
            .toList() ??
        const <String>[];
    if (names.isNotEmpty) return names.first;
    return _session.args?.title ?? 'Panggilan';
  }

  String _initials(String name) {
    final cleaned = name.trim();
    if (cleaned.isEmpty) return '?';
    return cleaned.characters.first.toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    final client = _session.client;
    if (client == null) return const SizedBox.shrink();
    _position ??= _defaultPosition();
    final size = _size;
    final remote = client.remoteRenderer;
    final showRemote =
        client.remoteVideoActive && remote != null && remote.srcObject != null;
    final local = client.localRenderer;
    final showLocal =
        !showRemote && !client.videoMuted && local.srcObject != null;
    final renderer = showRemote ? remote : (showLocal ? local : null);
    final muted = client.audioMuted;
    return Positioned(
      left: _position!.dx,
      top: _position!.dy,
      // Root overlay entries have no Material ancestor, which gives Text the
      // debug fallback style (yellow underlines). Keep a transparent Material
      // so the mini window text uses the normal theme style.
      child: DefaultTextStyle.merge(
        style: TextStyle(
          color: FluentTheme.of(context).resources.textFillColorPrimary,
        ),
        child: GestureDetector(
          onPanStart: (_) => setState(() => _dragging = true),
          onPanUpdate: (details) {
            setState(() {
              _position = _clamp(_position! + details.delta);
            });
          },
          onPanEnd: (_) => setState(() => _dragging = false),
          onTap: _session.expand,
          child: AnimatedContainer(
            duration:
                _dragging ? Duration.zero : const Duration(milliseconds: 180),
            width: size.width,
            height: size.height,
            decoration: BoxDecoration(
              color: _surfaceHigh,
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: _accent.withValues(alpha: 0.55)),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.45),
                  blurRadius: 18,
                  offset: const Offset(0, 8),
                ),
              ],
            ),
            child: ClipRRect(
              borderRadius: BorderRadius.circular(17),
              child: Stack(
                fit: StackFit.expand,
                children: [
                  if (renderer != null)
                    RepaintBoundary(
                      child: RTCVideoView(
                        renderer,
                        objectFit:
                            RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                        mirror: showLocal && client.frontCamera,
                      ),
                    )
                  else
                    Container(
                      color: _surface,
                      alignment: Alignment.center,
                      child: _avatar(),
                    ),
                  Positioned(
                    left: 0,
                    right: 0,
                    bottom: 0,
                    height: 92,
                    child: const DecoratedBox(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          colors: [Colors.transparent, Color(0xD9000000)],
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    left: 8,
                    right: 8,
                    top: 8,
                    child: Row(
                      children: [
                        Expanded(
                          child: Text(
                            _peerName,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              shadows: [
                                Shadow(color: Color(0x8A000000), blurRadius: 4),
                              ],
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Text(
                          client.callDuration,
                          style: const TextStyle(
                            color: Color(0xB3FFFFFF),
                            fontSize: 10,
                            fontFeatures: [FontFeature.tabularFigures()],
                          ),
                        ),
                      ],
                    ),
                  ),
                  Positioned(
                    left: 8,
                    right: 8,
                    bottom: 10,
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        _miniButton(
                          icon: muted ? FluentIcons.volume_disabled : FluentIcons.microphone,
                          active: muted,
                          onTap: () async {
                            await client.toggleAudio();
                            if (mounted) setState(() {});
                          },
                        ),
                        const SizedBox(width: 8),
                        _miniButton(
                          icon: FluentIcons.decline_call,
                          danger: true,
                          onTap: _session.end,
                        ),
                        const SizedBox(width: 8),
                        _miniButton(
                          icon: FluentIcons.full_screen,
                          onTap: _session.expand,
                        ),
                      ],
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

  Widget _avatar() {
    final peer = _session.args?.peer;
    final avatarId = peer?['avatar_media_id'];
    if (avatarId is int) {
      return AccountAvatar(
        account: peer,
        token: CallService.instance.accessToken,
        radius: 32,
      );
    }
    return Container(
      width: 60,
      height: 60,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: _accent.withValues(alpha: 0.25),
        shape: BoxShape.circle,
      ),
      child: Text(
        _initials(_peerName),
        style: const TextStyle(
          color: Colors.white,
          fontSize: 26,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
  }

  Widget _miniButton({
    required IconData icon,
    required VoidCallback onTap,
    bool active = false,
    bool danger = false,
  }) {
    final color = danger
        ? _danger
        : active
            ? Color(0x3DFFFFFF)
            : Colors.black.withValues(alpha: 0.55);
    return Button(
      onPressed: onTap,
      style: ButtonStyle(
        backgroundColor: WidgetStatePropertyAll(color),
        shape: const WidgetStatePropertyAll(CircleBorder()),
        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
      ),
      child: SizedBox(
        width: 34,
        height: 34,
        child: Icon(
          icon,
          size: 18,
          color: danger || active ? Colors.white : Color(0xB3FFFFFF),
        ),
      ),
    );
  }
}
