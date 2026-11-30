import 'package:flutter/material.dart';

import '../../services/call_session.dart';
import '../widgets/fit_video_view.dart';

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
  static const Color _danger = Color(0xFFE5484D);
  static const Color _accent = Color(0xFF4C8DFF);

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
    return portrait ? const Size(148, 206) : const Size(212, 148);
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
    final renderer = client.remoteRenderer;
    final showVideo = renderer != null && renderer.srcObject != null;
    final muted = client.audioMuted;
    return Positioned(
      left: _position!.dx,
      top: _position!.dy,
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
                if (showVideo)
                  RepaintBoundary(
                    child: FitVideoView(renderer: renderer, blurSigma: 10),
                  )
                else
                  Container(
                    color: _surface,
                    alignment: Alignment.center,
                    child: CircleAvatar(
                      radius: 30,
                      backgroundColor: _accent.withValues(alpha: 0.25),
                      child: Text(
                        _initials(_peerName),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 26,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                const DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      begin: Alignment.topCenter,
                      end: Alignment.bottomCenter,
                      colors: [Color(0x66000000), Color(0xCC000000)],
                    ),
                  ),
                ),
                Positioned(
                  left: 8,
                  right: 8,
                  top: 8,
                  child: Row(
                    children: [
                      Icon(
                        Icons.call,
                        color: _accent.withValues(alpha: 0.9),
                        size: 12,
                      ),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          client.callDuration.isEmpty
                              ? 'Panggilan'
                              : client.callDuration,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white70,
                            fontSize: 10,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Positioned(
                  left: 8,
                  right: 8,
                  bottom: 8,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        _peerName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 6),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          _miniButton(
                            icon: muted ? Icons.mic_off : Icons.mic,
                            active: muted,
                            onTap: () async {
                              await client.toggleAudio();
                              if (mounted) setState(() {});
                            },
                          ),
                          const SizedBox(width: 8),
                          _miniButton(
                            icon: Icons.call_end,
                            danger: true,
                            onTap: _session.end,
                          ),
                          const SizedBox(width: 8),
                          _miniButton(
                            icon: Icons.open_in_full,
                            onTap: _session.expand,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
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
            ? Colors.white24
            : Colors.black.withValues(alpha: 0.55);
    return Material(
      color: color,
      shape: const CircleBorder(),
      child: InkWell(
        customBorder: const CircleBorder(),
        onTap: onTap,
        child: SizedBox(
          width: 34,
          height: 34,
          child: Icon(
            icon,
            size: 18,
            color: danger || active ? Colors.white : Colors.white70,
          ),
        ),
      ),
    );
  }
}
