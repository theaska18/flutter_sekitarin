import 'package:fluent_ui/fluent_ui.dart';

import '../../l10n/ui_text.dart';

/// Compact Fluent back button shared by pushed business pages.
Widget businessBackButton(BuildContext context) {
  return Tooltip(
    message: UiText.t(context, 'Kembali'),
    child: IconButton(
      icon: const Icon(FluentIcons.back),
      onPressed: () => Navigator.of(context).maybePop(),
    ),
  );
}
