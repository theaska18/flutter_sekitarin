import 'package:flutter/material.dart';
import 'package:livekit_client/livekit_client.dart';

import '../../services/live_guest_room.dart';

/// Renders the host's own LiveKit camera track.
///
/// The main host stage shows the whole frame with a lightweight dimmed mirror
/// fill behind it (no GPU blur and no second decoder). The mini floating window
/// uses a single cover renderer so it stays cheap while the live runs.
class HostLivePreview extends StatelessWidget {
  const HostLivePreview({
    super.key,
    required this.room,
    this.fit = BoxFit.contain,
    this.mirror = true,
  });

  final LiveGuestRoom room;
  final BoxFit fit;
  final bool mirror;

  Widget _spinner() {
    return const ColoredBox(
      color: Colors.black,
      child: Center(
        child: SizedBox(
          width: 24,
          height: 24,
          child: CircularProgressIndicator(
            color: Colors.white,
            strokeWidth: 2,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: room,
      builder: (context, _) {
        final track = room.localVideo;
        if (track == null) return _spinner();
        final mirrorMode =
            mirror ? VideoViewMirrorMode.mirror : VideoViewMirrorMode.off;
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
        if (fit == BoxFit.cover) return SizedBox.expand(child: cover);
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
          ],
        );
      },
    );
  }
}
