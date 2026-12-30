import 'dart:ui' show ImageFilter;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_webrtc/flutter_webrtc.dart';

/// Video view that never crops the picture: the full frame is fitted, and any
/// empty area is filled with a blurred, mirrored copy of the same video (the
/// InfinityOne `FitVideoView` effect).
class FitVideoView extends StatelessWidget {
  const FitVideoView({
    super.key,
    required this.renderer,
    this.mirror = false,
    this.mirrorFill = true,
    this.background = Colors.black,
    this.blurSigma = 14,
  });

  final RTCVideoRenderer renderer;
  final bool mirror;
  final bool mirrorFill;
  final Color background;
  final double blurSigma;

  @override
  Widget build(BuildContext context) {
    if (!mirrorFill) {
      return RTCVideoView(
        renderer,
        objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
        mirror: mirror,
      );
    }

    final width = renderer.videoWidth.toDouble();
    final height = renderer.videoHeight.toDouble();
    final rawAspect = width > 0 && height > 0 ? width / height : 16 / 9;
    final aspect = rawAspect.clamp(9 / 16, 16 / 9);

    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(color: background),
        ClipRect(
          child: Opacity(
            opacity: 0.4,
            child: ImageFiltered(
              imageFilter: ImageFilter.blur(
                sigmaX: blurSigma,
                sigmaY: blurSigma,
              ),
              child: RTCVideoView(
                renderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                mirror: mirror,
              ),
            ),
          ),
        ),
        Center(
          child: AspectRatio(
            aspectRatio: aspect,
            child: ClipRect(
              child: RTCVideoView(
                renderer,
                objectFit: RTCVideoViewObjectFit.RTCVideoViewObjectFitCover,
                mirror: mirror,
              ),
            ),
          ),
        ),
      ],
    );
  }
}
