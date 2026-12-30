import 'dart:io';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/foundation.dart' show kIsWeb;

/// Shows a local image path on mobile and a blob URL on Flutter web.
class LocalImage extends StatelessWidget {
  const LocalImage(
    this.path, {
    super.key,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.frameBuilder,
  });

  final String path;
  final double? width;
  final double? height;
  final BoxFit fit;
  final ImageFrameBuilder? frameBuilder;

  @override
  Widget build(BuildContext context) {
    if (kIsWeb) {
      return Image.network(
        path,
        width: width,
        height: height,
        fit: fit,
        frameBuilder: frameBuilder,
      );
    }
    return Image.file(
      File(path),
      width: width,
      height: height,
      fit: fit,
      frameBuilder: frameBuilder,
    );
  }
}
