import 'dart:async';

import 'package:flutter/material.dart';
import 'package:video_player/video_player.dart';

/// Inline video player used for video posts and stories.
class VideoAttachment extends StatefulWidget {
  const VideoAttachment({
    super.key,
    required this.url,
    this.headers,
    this.fit = BoxFit.contain,
    this.autoPlay = false,
    this.loop = false,
    this.showControls = true,
    this.aspectRatio,
    this.paused = false,
  });

  final String url;
  final Map<String, String>? headers;
  final BoxFit fit;
  final bool autoPlay;
  final bool loop;
  final bool showControls;
  final double? aspectRatio;
  final bool paused;

  @override
  State<VideoAttachment> createState() => _VideoAttachmentState();
}

class _VideoAttachmentState extends State<VideoAttachment> {
  VideoPlayerController? _controller;
  bool _ready = false;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final controller = VideoPlayerController.networkUrl(
      Uri.parse(widget.url),
      httpHeaders: widget.headers ?? const {},
    );
    _controller = controller;
    controller.addListener(_onTick);
    try {
      await controller.initialize();
      if (!mounted) return;
      await controller.setLooping(widget.loop);
      if (widget.autoPlay && !widget.paused) await controller.play();
      if (mounted) setState(() => _ready = true);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _onTick() {
    if (!mounted) return;
    final controller = _controller;
    if (controller == null) return;
    if (controller.value.isInitialized) setState(() {});
  }

  @override
  void didUpdateWidget(covariant VideoAttachment oldWidget) {
    super.didUpdateWidget(oldWidget);
    final controller = _controller;
    if (controller == null || !_ready) return;
    if (oldWidget.paused != widget.paused) {
      if (widget.paused) {
        controller.pause();
      } else if (widget.autoPlay) {
        controller.play();
      }
    }
  }

  @override
  void dispose() {
    final controller = _controller;
    controller?.removeListener(_onTick);
    controller?.pause();
    controller?.dispose();
    super.dispose();
  }

  void _toggle() {
    final controller = _controller;
    if (controller == null || !_ready) return;
    if (controller.value.isPlaying) {
      controller.pause();
    } else {
      controller.play();
    }
  }

  @override
  Widget build(BuildContext context) {
    final controller = _controller;
    final ratio = widget.aspectRatio ??
        (_ready && controller != null && controller.value.aspectRatio > 0
            ? controller.value.aspectRatio
            : 16 / 9);
    Widget child;
    if (_failed || controller == null) {
      child = ColoredBox(
        color: Colors.black87,
        child: Center(
          child: Icon(
            _failed ? Icons.videocam_off_outlined : Icons.movie_outlined,
            color: Colors.white70,
            size: 38,
          ),
        ),
      );
    } else if (!_ready) {
      child = const ColoredBox(
        color: Colors.black87,
        child: Center(
          child: SizedBox(
            width: 24,
            height: 24,
            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
          ),
        ),
      );
    } else {
      child = Stack(
        fit: StackFit.expand,
        alignment: Alignment.center,
        children: [
          FittedBox(
            fit: widget.fit,
            clipBehavior: Clip.hardEdge,
            child: SizedBox(
              width: controller.value.size.width,
              height: controller.value.size.height,
              child: VideoPlayer(controller),
            ),
          ),
          if (widget.showControls)
            GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: _toggle,
              child: AnimatedOpacity(
                opacity: controller.value.isPlaying ? 0 : 1,
                duration: const Duration(milliseconds: 180),
                child: Center(
                  child: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: Colors.black54,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(
                      controller.value.isPlaying
                          ? Icons.pause
                          : Icons.play_arrow,
                      color: Colors.white,
                      size: 30,
                    ),
                  ),
                ),
              ),
            ),
        ],
      );
    }
    return AspectRatio(aspectRatio: ratio, child: child);
  }
}
