import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/rendering.dart';

import '../../l10n/ui_text.dart';
import 'fluent/app_dialogs.dart';

/// Shows a simple finger/mouse signature pad and returns PNG bytes.
Future<Uint8List?> showSignaturePad(BuildContext context, {String? title}) {
  return showAppDialog<Uint8List>(
    context: context,
    builder: (dialogContext) => _SignatureDialog(
      title: title ?? UiText.t(dialogContext, 'Tanda tangan'),
    ),
  );
}

class _SignatureDialog extends StatefulWidget {
  const _SignatureDialog({required this.title});
  final String title;

  @override
  State<_SignatureDialog> createState() => _SignatureDialogState();
}

class _SignatureDialogState extends State<_SignatureDialog> {
  final GlobalKey _boundaryKey = GlobalKey();
  final List<List<Offset>> _strokes = [];
  bool _saving = false;

  void _start(Offset p) {
    setState(() => _strokes.add([p]));
  }

  void _move(Offset p) {
    if (_strokes.isEmpty) return;
    setState(() => _strokes.last.add(p));
  }

  Future<void> _save() async {
    if (_saving) return;
    if (_strokes.isEmpty) {
      Navigator.of(context).pop(null);
      return;
    }
    setState(() => _saving = true);
    try {
      final boundary =
          _boundaryKey.currentContext?.findRenderObject()
              as RenderRepaintBoundary?;
      if (boundary == null) {
        if (mounted) Navigator.of(context).pop(null);
        return;
      }
      final image = await boundary.toImage(pixelRatio: 2.5);
      final data = await image.toByteData(format: ui.ImageByteFormat.png);
      final bytes = data?.buffer.asUint8List();
      if (mounted) Navigator.of(context).pop(bytes);
    } catch (_) {
      if (mounted) Navigator.of(context).pop(null);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final resources = theme.resources;
    return AppDialog(
      title: Row(
        children: [
          Icon(FluentIcons.edit, size: 20, color: theme.accentColor),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              widget.title,
              style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
            ),
          ),
        ],
      ),
      content: SizedBox(
        width: 430,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              UiText.t(context, 'Tanda tangan di sini'),
              style: TextStyle(
                fontSize: 11.5,
                color: resources.textFillColorSecondary,
              ),
            ),
            const SizedBox(height: 6),
            RepaintBoundary(
              key: _boundaryKey,
              child: Container(
                height: 180,
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(
                    color: resources.controlStrokeColorDefault,
                  ),
                ),
                clipBehavior: Clip.antiAlias,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onPanStart: (d) => _start(d.localPosition),
                  onPanUpdate: (d) => _move(d.localPosition),
                  onPanEnd: (_) {},
                  child: CustomPaint(
                    painter: _SignaturePainter(_strokes),
                    size: Size.infinite,
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
      actions: [
        Button(
          onPressed: _strokes.isEmpty ? null : () => setState(_strokes.clear),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(FluentIcons.clear, size: 17),
              const SizedBox(width: 6),
              Text(UiText.t(context, 'Hapus')),
            ],
          ),
        ),
        Button(
          onPressed: () => Navigator.of(context).pop(null),
          child: Text(UiText.t(context, 'Batal')),
        ),
        FilledButton(
          onPressed: _saving ? null : _save,
          child: Text(UiText.t(context, 'Simpan tanda tangan')),
        ),
      ],
    );
  }
}

class _SignaturePainter extends CustomPainter {
  _SignaturePainter(this.strokes);
  final List<List<Offset>> strokes;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..strokeWidth = 2.6
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round
      ..style = PaintingStyle.stroke;
    for (final stroke in strokes) {
      if (stroke.isEmpty) continue;
      if (stroke.length == 1) {
        canvas.drawCircle(stroke.first, 1.5, paint..style = PaintingStyle.fill);
        paint.style = PaintingStyle.stroke;
        continue;
      }
      final path = Path()..moveTo(stroke.first.dx, stroke.first.dy);
      for (var i = 1; i < stroke.length; i++) {
        path.lineTo(stroke[i].dx, stroke[i].dy);
      }
      canvas.drawPath(path, paint);
    }
  }

  @override
  bool shouldRepaint(covariant _SignaturePainter oldDelegate) => true;
}
