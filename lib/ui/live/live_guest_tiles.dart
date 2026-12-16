import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../l10n/ui_text.dart';
import '../../services/live_guest_room.dart';

/// Adaptive video layout for joined guests:
/// 1 video fills the panel, 2 are stacked top/bottom, 3-4 use a 2-column grid.
class LiveGuestVideoLayout extends StatelessWidget {
  const LiveGuestVideoLayout({
    super.key,
    required this.room,
    this.showLocal = false,
    this.spacing = 6,
    this.radius = 12,
  });

  final LiveGuestRoom room;
  final bool showLocal;
  final double spacing;
  final double radius;

  Widget _tile(
    BuildContext context, {
    required String name,
    required VideoTrack track,
    required bool local,
  }) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(radius),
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
                local ? UiText.t(context, 'Kamu') : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _gridRow(List<Widget?> cells) {
    final children = <Widget>[];
    for (var i = 0; i < cells.length; i++) {
      if (i > 0) children.add(SizedBox(width: spacing));
      final cell = cells[i];
      children.add(Expanded(child: cell ?? const SizedBox.shrink()));
    }
    return Row(children: children);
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
          if (tiles.length >= 4) break;
          tiles.add(_tile(
            context,
            name: video.name,
            track: video.track,
            local: false,
          ));
        }
        if (tiles.isEmpty) return const SizedBox.shrink();
        if (tiles.length == 1) return tiles.first;
        if (tiles.length == 2) {
          return Column(
            children: [
              Expanded(child: tiles[0]),
              SizedBox(height: spacing),
              Expanded(child: tiles[1]),
            ],
          );
        }
        return Column(
          children: [
            Expanded(child: _gridRow([tiles[0], tiles[1]])),
            SizedBox(height: spacing),
            Expanded(
              child: tiles.length == 3
                  ? LayoutBuilder(
                      builder: (context, constraints) {
                        final width = (constraints.maxWidth - spacing) / 2;
                        return Center(
                          child: SizedBox(width: width, child: tiles[2]),
                        );
                      },
                    )
                  : _gridRow([tiles[2], tiles[3]]),
            ),
          ],
        );
      },
    );
  }
}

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
