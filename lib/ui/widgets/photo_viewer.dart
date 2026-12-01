import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';
import 'app_network_image.dart';

/// Standard in-app photo viewer: black backdrop, pinch-to-zoom (0.5x–4x),
/// a close button, and no extra actions. Use this for every photo preview so
/// the interaction is identical across the app.
Future<void> showPhotoViewer(
  BuildContext context, {
  required String url,
  Map<String, String>? headers,
}) {
  return showDialog<void>(
    context: context,
    barrierColor: Colors.black87,
    builder: (dialogContext) {
      final height = MediaQuery.sizeOf(dialogContext).height;
      return Dialog(
        backgroundColor: Colors.black,
        insetPadding: const EdgeInsets.all(8),
        child: SafeArea(
          child: Stack(
            children: [
              SizedBox(
                width: double.infinity,
                height: height * 0.8,
                child: InteractiveViewer(
                  minScale: 0.5,
                  maxScale: 4,
                  child: AppNetworkImage(
                    url: url,
                    headers: headers,
                    fit: BoxFit.contain,
                    errorWidget: Center(
                      child: Text(
                        UiText.t(dialogContext, 'Foto tidak dapat dimuat.'),
                        style: const TextStyle(color: Colors.white70),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                top: 0,
                right: 0,
                child: IconButton(
                  icon: const Icon(Icons.close, color: Colors.white),
                  tooltip: UiText.t(dialogContext, 'Tutup'),
                  onPressed: () => Navigator.of(dialogContext).pop(),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
