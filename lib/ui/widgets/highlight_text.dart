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
    this.mentionStyle,
  });

  final String text;
  final String? query;
  final TextStyle? style;

  /// Style applied to the matched part. Defaults to bold + primary colour.
  final TextStyle? highlightStyle;
  final int? maxLines;
  final TextOverflow overflow;
  final TextAlign? textAlign;

  /// Optional style for @handle / @all mentions in chat bubbles.
  final TextStyle? mentionStyle;

  static List<InlineSpan> spans(
    String text,
    String query, {
    TextStyle? highlightStyle,
    TextStyle? mentionStyle,
  }) {
    if (mentionStyle != null) {
      final mentionRe = RegExp(r'(?<![A-Za-z0-9._-])@[A-Za-z0-9._-]+');
      final result = <InlineSpan>[];
      var index = 0;
      for (final match in mentionRe.allMatches(text)) {
        if (match.start > index) {
          result.addAll(
            spans(
              text.substring(index, match.start),
              query,
              highlightStyle: highlightStyle,
            ),
          );
        }
        result.add(TextSpan(text: match.group(0), style: mentionStyle));
        index = match.end;
      }
      if (index < text.length) {
        result.addAll(
          spans(
            text.substring(index),
            query,
            highlightStyle: highlightStyle,
          ),
        );
      }
      return result.isEmpty ? [TextSpan(text: text)] : result;
    }
    final needle = query.trim();
    if (needle.isEmpty) return [TextSpan(text: text)];
    final lowerText = text.toLowerCase();
    final lowerNeedle = needle.toLowerCase();
    final out = <InlineSpan>[];
    var index = 0;
    while (index < text.length) {
      final found = lowerText.indexOf(lowerNeedle, index);
      if (found < 0) {
        out.add(TextSpan(text: text.substring(index)));
        break;
      }
      if (found > index) {
        out.add(TextSpan(text: text.substring(index, found)));
      }
      out.add(TextSpan(
        text: text.substring(found, found + needle.length),
        style: highlightStyle,
      ));
      index = found + needle.length;
    }
    return out.isEmpty ? [TextSpan(text: text)] : out;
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
        children: spans(
          text,
          query ?? '',
          highlightStyle: highlight,
          mentionStyle: mentionStyle,
        ),
      ),
      style: style,
      maxLines: maxLines,
      overflow: overflow,
      textAlign: textAlign,
    );
  }
}
