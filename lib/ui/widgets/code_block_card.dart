import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';

import '../../l10n/ui_text.dart';

/// Compact code block with line numbers, horizontal scrolling and copy button.
class CodeBlockCard extends StatefulWidget {
  const CodeBlockCard({
    super.key,
    required this.code,
    this.language,
    required this.color,
    required this.dark,
  });

  final String code;
  final String? language;
  final Color color;
  final bool dark;

  @override
  State<CodeBlockCard> createState() => _CodeBlockCardState();
}

class _CodeBlockCardState extends State<CodeBlockCard> {
  Timer? _resetTimer;
  bool _copied = false;

  @override
  void dispose() {
    _resetTimer?.cancel();
    super.dispose();
  }

  Future<void> _copy() async {
    await Clipboard.setData(ClipboardData(text: widget.code));
    if (!mounted) return;
    setState(() => _copied = true);
    _resetTimer?.cancel();
    _resetTimer = Timer(const Duration(milliseconds: 1500), () {
      if (mounted) setState(() => _copied = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final color = widget.color;
    final dark = widget.dark;
    final lines = widget.code.split('\n');
    final language = (widget.language ?? '').trim();
    final lineNoWidth =
        (lines.length.toString().length * 8.0 + 12).clamp(28.0, 48.0);
    final mono = TextStyle(
      fontFamily: 'monospace',
      fontSize: 12,
      height: 1.45,
      color: color,
    );
    final lineNoStyle = TextStyle(
      fontFamily: 'monospace',
      fontSize: 11.5,
      height: 1.45,
      color: color.withValues(alpha: 0.42),
    );
    return ConstrainedBox(
      constraints: const BoxConstraints(minWidth: 210, maxWidth: 420),
      child: Container(
        margin: const EdgeInsets.symmetric(vertical: 2),
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: color.withValues(alpha: dark ? 0.15 : 0.11),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: color.withValues(alpha: dark ? 0.24 : 0.17),
            width: 0.7,
          ),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(9, 4, 4, 3),
              child: Row(
                children: [
                  Icon(
                    FluentIcons.code,
                    size: 12,
                    color: color.withValues(alpha: 0.68),
                  ),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      language.isEmpty
                          ? UiText.t(context, 'Kode')
                          : language.toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.4,
                        color: color.withValues(alpha: 0.68),
                      ),
                    ),
                  ),
                  Tooltip(
                    message: UiText.t(context, 'Salin'),
                    child: SizedBox(
                      width: 28,
                      height: 28,
                      child: IconButton(
                        onPressed: _copy,
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                        ),
                        icon: Icon(
                          _copied
                              ? FluentIcons.check_mark
                              : FluentIcons.copy,
                          size: 13,
                          color: _copied
                              ? color
                              : color.withValues(alpha: 0.72),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              height: 0.5,
              color: color.withValues(alpha: 0.14),
            ),
            ConstrainedBox(
              constraints: const BoxConstraints(maxHeight: 280),
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(8, 6, 10, 8),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    SizedBox(
                      width: lineNoWidth,
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          for (var i = 0; i < lines.length; i++)
                            Text('${i + 1}', style: lineNoStyle),
                        ],
                      ),
                    ),
                    const SizedBox(width: 8),
                    Flexible(
                      child: SingleChildScrollView(
                        scrollDirection: Axis.horizontal,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            for (final line in lines)
                              Text(
                                line.isEmpty ? ' ' : line,
                                softWrap: false,
                                style: mono,
                              ),
                          ],
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
