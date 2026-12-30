import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../l10n/ui_text.dart';
import '../../services/live_guest_room.dart';
import 'live_widgets.dart';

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
          const ColoredBox(color: Color(0x8A000000)),
          MirrorVideoFill(
            background: VideoTrackRenderer(
              track,
              fit: VideoViewFit.cover,
              mirrorMode:
                  local ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off,
            ),
            foreground: RepaintBoundary(
              child: VideoTrackRenderer(
                track,
                fit: VideoViewFit.contain,
                mirrorMode: local
                    ? VideoViewMirrorMode.mirror
                    : VideoViewMirrorMode.off,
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

/// Meeting-style layout for the host: host video + every joined guest in one
/// stage. 2 tiles stack vertically, 3 use a 2-column grid, 4 use a 2x2 grid.
/// Guests without a subscribed track yet get a named placeholder tile.
class LiveMeetingLayout extends StatelessWidget {
  const LiveMeetingLayout({
    super.key,
    required this.room,
    required this.hostView,
    required this.hostName,
    required this.guests,
    this.spacing = 3,
    this.localGuestId,
    this.showLocal = false,
  });

  final LiveGuestRoom room;
  final Widget hostView;
  final String hostName;
  final List<Map<String, dynamic>> guests;
  final double spacing;
  final int? localGuestId;
  final bool showLocal;

  Widget _labelOverlay(BuildContext context, String name) {
    return Positioned(
      left: 0,
      right: 0,
      bottom: 0,
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 14, 8, 7),
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              Colors.transparent,
              Colors.black.withValues(alpha: 0.72),
            ],
          ),
        ),
        child: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }

  Widget _placeholder(BuildContext context, Map<String, dynamic> guest) {
    final name = '${guest['display_name'] ?? ''}'.trim();
    return Stack(
      fit: StackFit.expand,
      children: [
        const ColoredBox(color: Color(0xFF151922)),
        Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              LiveAvatar(host: guest, radius: 24),
              const SizedBox(height: 8),
              const SizedBox(
                width: 16,
                height: 16,
                child: ProgressRing(
                  strokeWidth: 2,
                  activeColor: Color(0x8AFFFFFF),
                ),
              ),
            ],
          ),
        ),
        _labelOverlay(
          context,
          name.isEmpty ? UiText.t(context, 'Peserta') : name,
        ),
      ],
    );
  }

  Widget _videoTile(
    BuildContext context, {
    required String name,
    required VideoTrack track,
    bool local = false,
  }) {
    final mirrorMode =
        local ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off;
    final cover = RepaintBoundary(
      child: VideoTrackRenderer(
        track,
        fit: VideoViewFit.cover,
        mirrorMode: mirrorMode,
      ),
    );
    final contain = RepaintBoundary(
      child: VideoTrackRenderer(
        track,
        fit: VideoViewFit.contain,
        mirrorMode: mirrorMode,
      ),
    );
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: ClipRect(
            child: Transform.scale(
              scale: 1.15,
              child: Opacity(opacity: 0.4, child: cover),
            ),
          ),
        ),
        Positioned.fill(
          child: ColoredBox(color: Colors.black.withValues(alpha: 0.42)),
        ),
        Positioned.fill(child: contain),
        _labelOverlay(context, local ? UiText.t(context, 'Kamu') : name),
      ],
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
        final videos = <String, LiveGuestVideo>{
          for (final video in room.videos) video.identity: video,
        };
        final tiles = <Widget>[
          Stack(
            fit: StackFit.expand,
            children: [
              hostView,
              if (hostName.isNotEmpty) _labelOverlay(context, hostName),
            ],
          ),
        ];
        for (final guest in guests) {
          if (tiles.length >= 4) break;
          final gid = guest['guest_id'];
          if (showLocal &&
              gid is int &&
              gid == localGuestId &&
              room.localVideo != null) {
            tiles.add(_videoTile(
              context,
              name: UiText.t(context, 'Kamu'),
              track: room.localVideo!,
              local: true,
            ));
            continue;
          }
          final video = gid is int ? videos['guest_$gid'] : null;
          if (video != null) {
            tiles.add(_videoTile(
              context,
              name: video.name,
              track: video.track,
            ));
          } else {
            tiles.add(_placeholder(context, guest));
          }
        }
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

/// Fills a tile with the full video (`contain`) and puts a blurred, mirrored
/// copy of the same video in any empty letterbox space.
class MirrorVideoFill extends StatelessWidget {
  const MirrorVideoFill({
    super.key,
    required this.background,
    required this.foreground,
    this.blur = 18,
    this.dim = 0.24,
  });

  final Widget background;
  final Widget foreground;
  final double blur;
  final double dim;

  @override
  Widget build(BuildContext context) {
    return Stack(
      fit: StackFit.expand,
      children: [
        Positioned.fill(
          child: ClipRect(
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(sigmaX: blur, sigmaY: blur),
              child: Transform.scale(
                scale: 1.2,
                child: SizedBox.expand(child: background),
              ),
            ),
          ),
        ),
        Positioned.fill(
          child: ColoredBox(color: Colors.black.withValues(alpha: dim)),
        ),
        Positioned.fill(child: SizedBox.expand(child: foreground)),
      ],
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
            const ColoredBox(color: Color(0x8A000000)),
            MirrorVideoFill(
              background: VideoTrackRenderer(
                track,
                fit: VideoViewFit.cover,
                mirrorMode: local
                    ? VideoViewMirrorMode.mirror
                    : VideoViewMirrorMode.off,
              ),
              foreground: RepaintBoundary(
                child: VideoTrackRenderer(
                  track,
                  fit: VideoViewFit.contain,
                  mirrorMode: local
                      ? VideoViewMirrorMode.mirror
                      : VideoViewMirrorMode.off,
                ),
              ),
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
