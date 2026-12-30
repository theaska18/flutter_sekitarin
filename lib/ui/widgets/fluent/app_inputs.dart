import 'package:fluent_ui/fluent_ui.dart';

/// Fluent text input with an optional label and validation error.
class AppTextField extends StatelessWidget {
  const AppTextField({
    super.key,
    this.controller,
    this.label,
    this.placeholder,
    this.errorText,
    this.obscureText = false,
    this.readOnly = false,
    this.maxLines = 1,
    this.keyboardType,
    this.onChanged,
    this.onSubmitted,
    this.autofocus = false,
  });

  final TextEditingController? controller;
  final String? label;
  final String? placeholder;
  final String? errorText;
  final bool obscureText;
  final bool readOnly;
  final int maxLines;
  final TextInputType? keyboardType;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final bool autofocus;

  @override
  Widget build(BuildContext context) {
    final field = obscureText
        ? PasswordBox(
            controller: controller,
            placeholder: placeholder,
            readOnly: readOnly,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
          )
        : TextBox(
            controller: controller,
            placeholder: placeholder,
            readOnly: readOnly,
            maxLines: maxLines,
            keyboardType: keyboardType,
            onChanged: onChanged,
            onSubmitted: onSubmitted,
            autofocus: autofocus,
          );
    if (label == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(label!, style: const TextStyle(fontSize: 12)),
          const SizedBox(height: 4),
        ],
        field,
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).accentColor.dark,
            ),
          ),
        ],
      ],
    );
  }
}
