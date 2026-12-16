import 'package:flutter/material.dart';

import '../../l10n/ui_text.dart';

/// Short bio that shows a compact two-line preview with an expand toggle when
/// the text does not fit.
class ExpandableBio extends StatefulWidget {
  const ExpandableBio(this.text, {super.key, this.maxLines = 2});

  final String text;
  final int maxLines;

  @override
  State<ExpandableBio> createState() => _ExpandableBioState();
}

class _ExpandableBioState extends State<ExpandableBio> {
  bool _expanded = false;

  @override
  Widget build(BuildContext context) {
    final text = widget.text.trim();
    if (text.isEmpty) return const SizedBox.shrink();
    return LayoutBuilder(
      builder: (context, constraints) {
        const style = TextStyle(fontSize: 13, height: 1.3);
        final painter = TextPainter(
          text: TextSpan(text: text, style: style),
          maxLines: widget.maxLines,
          textDirection: Directionality.of(context),
        )..layout(maxWidth: constraints.maxWidth);
        final overflows = painter.didExceedMaxLines;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              text,
              maxLines: _expanded ? null : widget.maxLines,
              overflow: _expanded ? null : TextOverflow.ellipsis,
              style: style,
            ),
            if (overflows)
              TextButton(
                onPressed: () => setState(() => _expanded = !_expanded),
                style: TextButton.styleFrom(
                  minimumSize: const Size(0, 36),
                  padding: const EdgeInsets.symmetric(horizontal: 2),
                  tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  visualDensity: VisualDensity.compact,
                ),
                child: Text(
                  UiText.t(
                    context,
                    _expanded ? 'Lebih sedikit' : 'Selengkapnya',
                  ),
                  style: const TextStyle(fontSize: 12),
                ),
              ),
          ],
        );
      },
    );
  }
}
