import 'package:flutter/material.dart';

/// Shared network image widget.
///
/// Every image must show a loading state. Small UI images (avatars, thumbnails)
/// should use [lowQuality] with a small [thumbnailWidth] so they stay light;
/// full-screen viewers use the default (full-resolution) mode.
class AppNetworkImage extends StatelessWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.headers,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.lowQuality = false,
    this.thumbnailWidth = 300,
    this.errorWidget,
  });

  final String url;
  final Map<String, String>? headers;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool lowQuality;
  final int thumbnailWidth;
  final Widget? errorWidget;

  @override
  Widget build(BuildContext context) {
    return Image.network(
      url,
      headers: headers,
      width: width,
      height: height,
      fit: fit,
      cacheWidth: lowQuality ? thumbnailWidth : null,
      filterQuality: lowQuality ? FilterQuality.low : FilterQuality.medium,
      loadingBuilder: (context, child, progress) {
        if (progress == null) return child;
        final value = progress.expectedTotalBytes != null
            ? progress.cumulativeBytesLoaded / progress.expectedTotalBytes!
            : null;
        return SizedBox(
          width: width,
          height: height,
          child: ColoredBox(
            color: Colors.black12,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: CircularProgressIndicator(
                  strokeWidth: 2,
                  value: value,
                ),
              ),
            ),
          ),
        );
      },
      errorBuilder: (_, __, ___) =>
          errorWidget ??
          const ColoredBox(
            color: Colors.black12,
            child: Center(child: Icon(Icons.broken_image)),
          ),
    );
  }
}
