import 'package:fluent_ui/fluent_ui.dart';

import '../theme.dart';

/// Draws [text] with every case-insensitive match of [query] emphasised.
///
/// Used by search results and filtered lists so the matching part of a name or
/// username is immediately visible.
class HighlightText extends StatelessWidget {
  const HighlightText(
    this.text, {
    super.key,
    required this.query,
    this.style,
    this.highlightStyle,
    this.maxLines,
    this.overflow = TextOverflow.clip,
    this.textAlign,
  });

  final String text;
  final String? query;
  final TextStyle? style;

  /// Style applied to the matched part. Defaults to bold + primary colour.
  final TextStyle? highlightStyle;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  static List<InlineSpan> spans(
    String text,
    String query, {
    TextStyle? highlightStyle,
  }) {
    final needle = query.trim();
    if (needle.isEmpty) return [TextSpan(text: text)];
    final lowerText = text.toLowerCase();
    final lowerNeedle = needle.toLowerCase();
    final spans = <InlineSpan>[];
    var index = 0;
    while (index < text.length) {
      final found = lowerText.indexOf(lowerNeedle, index);
      if (found < 0) {
        spans.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (found > index) {
        spans.add(TextSpan(text: text.substring(index, found)));
      }
      spans.add(TextSpan(
        text: text.substring(found, found + needle.length),
        style: highlightStyle,
      ));
      index = found + needle.length;
    }
    return spans.isEmpty ? [TextSpan(text: text)] : spans;
  }

  @override
  Widget build(BuildContext context) {
    final accent = context.sekitar.info;
    final highlight = highlightStyle ??
        TextStyle(
          fontWeight: FontWeight.w800,
          color: accent,
          backgroundColor: accent.withValues(alpha: 0.14),
        );
    return Text.rich(
      TextSpan(
        text: '',
        children: spans(text, query ?? '', highlightStyle: highlight),
      ),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
