import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../l10n/ui_text.dart';
import '../../services/live_guest_room.dart';

/// Renders subscribed LiveKit guest video tracks as compact tiles.
class LiveGuestTiles extends StatelessWidget {
  const LiveGuestTiles({
    super.key,
    required this.room,
    this.showLocal = false,
    this.width = 78,
    this.height = 104,
  });

  final LiveGuestRoom room;
  final bool showLocal;
  final double width;
  final double height;

  Widget _tile(
    BuildContext context, {
    required String name,
    required VideoTrack track,
    required bool local,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: SizedBox(
        width: width,
        height: height,
        child: Stack(
          fit: StackFit.expand,
          children: [
            const ColoredBox(color: Colors.black54),
            VideoTrackRenderer(
              track,
              fit: VideoViewFit.cover,
              mirrorMode:
                  local ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off,
            ),
            Positioned(
              left: 0,
              right: 0,
              bottom: 0,
              child: Container(
                padding: const EdgeInsets.fromLTRB(5, 8, 5, 4),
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
                  local ? UiText.t(context, 'Kamu') : name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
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
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        final tiles = <Widget>[];
        if (showLocal && room.localVideo != null) {
          tiles.add(_tile(
            context,
            name: UiText.t(context, 'Kamu'),
            track: room.localVideo!,
            local: true,
          ));
        }
        for (final video in room.videos) {
          tiles.add(_tile(
            context,
            name: video.name,
            track: video.track,
            local: false,
          ));
        }
        if (tiles.isEmpty) return const SizedBox.shrink();
        return Wrap(
          spacing: 6,
          runSpacing: 6,
          children: tiles,
        );
      },
    );
  }
}
