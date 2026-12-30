import 'package:fluent_ui/fluent_ui.dart';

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
    barrierDismissible: true,
    barrierColor: const Color(0xDD000000),
    builder: (dialogContext) {
      final height = MediaQuery.sizeOf(dialogContext).height;
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(8),
          child: Container(
            color: Colors.black,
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
                            style: const TextStyle(color: Color(0xB3FFFFFF)),
                          ),
                        ),
                      ),
                    ),
                  ),
                  Positioned(
                    top: 0,
                    right: 0,
                    child: Tooltip(
                      message: UiText.t(dialogContext, 'Tutup'),
                      child: IconButton(
                        icon: const Icon(
                          FluentIcons.chrome_close,
                          color: Colors.white,
                        ),
                        onPressed: () => Navigator.of(dialogContext).pop(),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    },
  );
}
