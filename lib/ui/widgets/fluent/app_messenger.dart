import 'package:fluent_ui/fluent_ui.dart';

/// Shows a short Fluent InfoBar toast above the current page using the
/// package's built-in popup InfoBar overlay.
void showAppToast(
  BuildContext context,
  String message, {
  bool error = false,
  Duration duration = const Duration(seconds: 3),
}) {
  displayInfoBar(
    context,
    duration: duration,
    builder: (context, close) => InfoBar(
      title: Text(message),
      severity: error ? InfoBarSeverity.error : InfoBarSeverity.info,
      onClose: close,
    ),
  );
}
