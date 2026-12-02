import 'package:flutter/material.dart';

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
    final scheme = Theme.of(context).colorScheme;
    final border = OutlineInputBorder(
      borderRadius: BorderRadius.circular(22),
      borderSide: BorderSide(color: scheme.outlineVariant.withValues(alpha: 0.8)),
    );
    return TextField(
      controller: widget.controller,
      focusNode: _focus,
      autofocus: widget.autofocus,
      onChanged: widget.onChanged,
      textInputAction: TextInputAction.search,
      style: const TextStyle(fontSize: 13),
      decoration: InputDecoration(
        isDense: true,
        contentPadding:
            const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
        hintText: widget.hint,
        hintStyle: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
        prefixIcon: _focused
            ? IconButton(
                tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.arrow_back, size: 19),
                onPressed: () => _focus.unfocus(),
              )
            : const Icon(Icons.search, size: 18),
        prefixIconConstraints:
            const BoxConstraints(minWidth: 38, minHeight: 36),
        suffixIcon: widget.showClear
            ? IconButton(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
                icon: const Icon(Icons.close, size: 17),
                tooltip: MaterialLocalizations.of(context).deleteButtonTooltip,
                onPressed: widget.onClear,
              )
            : null,
        border: border,
        enabledBorder: border,
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(22),
          borderSide: BorderSide(color: scheme.primary, width: 1.5),
        ),
        filled: true,
        fillColor: scheme.surface,
      ),
    );
  }
}
