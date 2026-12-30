import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show TextInputAction;

import '../../l10n/ui_text.dart';

/// Shared search field used by the chat list, call log and map so the filter
/// text has exactly the same height, radius and typography everywhere.
///
/// While focused the leading icon becomes a back arrow that leaves the search
/// mode (the shell hides its header/menu meanwhile).
class AppSearchField extends StatefulWidget {
  const AppSearchField({
    super.key,
    required this.controller,
    required this.hint,
    required this.onChanged,
    this.showClear = false,
    this.onClear,
    this.focusNode,
    this.autofocus = false,
    this.onFocusChange,
  });

  final TextEditingController controller;
  final String hint;
  final ValueChanged<String> onChanged;
  final bool showClear;
  final VoidCallback? onClear;
  final FocusNode? focusNode;
  final bool autofocus;
  final ValueChanged<bool>? onFocusChange;

  @override
  State<AppSearchField> createState() => _AppSearchFieldState();
}

class _AppSearchFieldState extends State<AppSearchField> {
  FocusNode? _internal;
  bool _focused = false;

  FocusNode get _focus => widget.focusNode ?? _internal!;

  @override
  void initState() {
    super.initState();
    if (widget.focusNode == null) _internal = FocusNode();
    _focus.addListener(_handleFocus);
  }

  @override
  void dispose() {
    _focus.removeListener(_handleFocus);
    _internal?.dispose();
    super.dispose();
  }

  void _handleFocus() {
    final focused = _focus.hasFocus;
    if (focused == _focused) return;
    setState(() => _focused = focused);
    widget.onFocusChange?.call(focused);
  }

  @override
  Widget build(BuildContext context) {
    final l10n = FluentLocalizations.of(context);
    return SizedBox(
      height: 38,
      child: TextBox(
        controller: widget.controller,
        focusNode: _focus,
        autofocus: widget.autofocus,
        onChanged: widget.onChanged,
        textInputAction: TextInputAction.search,
        style: const TextStyle(fontSize: 13),
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        placeholder: widget.hint,
        placeholderStyle: TextStyle(
          fontSize: 13,
          color: FluentTheme.of(context).resources.textFillColorSecondary,
        ),
        prefix: _focused
            ? IconButton(
                onPressed: () => _focus.unfocus(),
                icon: Tooltip(
                  message: l10n.backButtonTooltip,
                  child: const Icon(FluentIcons.back, size: 17),
                ),
              )
            : const Padding(
                padding: EdgeInsetsDirectional.only(start: 10),
                child: Icon(FluentIcons.search, size: 16),
              ),
        suffix: widget.showClear
            ? IconButton(
                onPressed: widget.onClear,
                icon: Tooltip(
                  message: UiText.t(context, 'Hapus'),
                  child: Icon(FluentIcons.clear, size: 15),
                ),
              )
            : null,
      ),
    );
  }
}
