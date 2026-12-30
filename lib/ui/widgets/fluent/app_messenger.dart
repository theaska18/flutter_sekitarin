import 'package:fluent_ui/fluent_ui.dart';

/// Shows a short Fluent InfoBar toast above the current page.
void showAppToast(
  BuildContext context,
  String message, {
  bool error = false,
  Duration duration = const Duration(seconds: 3),
}) {
  late final OverlayEntry entry;
  entry = OverlayEntry(
    builder: (context) {
      return Positioned(
        left: 16,
        right: 16,
        bottom: 24,
        child: IgnorePointer(
          ignoring: false,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 520),
              child: InfoBar(
                title: Text(message),
                severity:
                    error ? InfoBarSeverity.error : InfoBarSeverity.info,
                onClose: () => entry.remove(),
              ),
            ),
          ),
        ),
      );
    },
  );
  Overlay.of(context, rootOverlay: true).insert(entry);
  Future<void>.delayed(duration, () {
    if (entry.mounted) entry.remove();
  });
}
