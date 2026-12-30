import 'package:fluent_ui/fluent_ui.dart';

/// Compact Fluent 2 waveform used for recording previews and voice-note
/// playback. Bars are painted (not built as widgets) so the 120 ms live
/// recording update stays cheap.
class VoiceWaveformBar extends StatelessWidget {
  const VoiceWaveformBar({
    super.key,
    required this.values,
    required this.activeColor,
    required this.inactiveColor,
    this.progress = 0,
    this.height = 32,
    this.showPlayhead = false,
    this.onSeek,
    this.width,
  });

  /// Normalized amplitudes in `0..1`. `0` renders as an empty baseline slot.
  final List<double> values;
  final Color activeColor;
  final Color inactiveColor;

  /// Played fraction in `0..1`. Ignored for recording (pass `1`).
  final double progress;
  final double height;
  final bool showPlayhead;

  /// Called with the tapped/dragged fraction in `0..1`.
  final ValueChanged<double>? onSeek;
  final double? width;

  @override
  Widget build(BuildContext context) {
    final content = SizedBox(
      height: height,
      width: width,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final maxWidth = constraints.hasBoundedWidth
              ? constraints.maxWidth
              : 148.0;
          void seek(Offset local) {
            if (onSeek == null || maxWidth <= 0) return;
            onSeek!((local.dx / maxWidth).clamp(0.0, 1.0));
          }

          final canvas = CustomPaint(
            size: Size(maxWidth, height),
            painter: VoiceWaveformPainter(
              values: values,
              activeColor: activeColor,
              inactiveColor: inactiveColor,
              progress: progress.clamp(0.0, 1.0),
              showPlayhead: showPlayhead,
            ),
          );
          if (onSeek == null) return canvas;
          return GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTapDown: (details) => seek(details.localPosition),
            onHorizontalDragStart: (details) => seek(details.localPosition),
            onHorizontalDragUpdate: (details) => seek(details.localPosition),
            child: canvas,
          );
        },
      ),
    );
    return content;
  }
}

class VoiceWaveformPainter extends CustomPainter {
  const VoiceWaveformPainter({
    required this.values,
    required this.activeColor,
    required this.inactiveColor,
    required this.progress,
    required this.showPlayhead,
  });

  final List<double> values;
  final Color activeColor;
  final Color inactiveColor;
  final double progress;
  final bool showPlayhead;

  @override
  void paint(Canvas canvas, Size size) {
    if (values.isEmpty || size.width <= 0 || size.height <= 0) return;
    final count = values.length;
    final gap = count > 32 ? 1.5 : 2.0;
    final barWidth =
        ((size.width - gap * (count - 1)) / count).clamp(1.5, 6.0);
    final totalWidth = barWidth * count + gap * (count - 1);
    final startX = (size.width - totalWidth) / 2;
    final maxBar = size.height - 4;
    const minBar = 4.0;

    void drawBars(Color color) {
      final paint = Paint()..color = color;
      for (var i = 0; i < count; i++) {
        final value = values[i].clamp(0.0, 1.0);
        final barHeight = (minBar + value * (maxBar - minBar)).clamp(
          minBar,
          size.height,
        );
        final left = startX + i * (barWidth + gap);
        final top = (size.height - barHeight) / 2;
        canvas.drawRRect(
          RRect.fromRectAndRadius(
            Rect.fromLTWH(left, top, barWidth, barHeight),
            Radius.circular(barWidth / 2),
          ),
          paint,
        );
      }
    }

    drawBars(inactiveColor);
    if (progress > 0) {
      canvas.save();
      canvas.clipRect(Rect.fromLTWH(0, 0, size.width * progress, size.height));
      drawBars(activeColor);
      canvas.restore();
    }
    if (showPlayhead) {
      final x = (size.width * progress).clamp(1.0, size.width - 1.0);
      final paint = Paint()
        ..color = activeColor
        ..strokeWidth = 2
        ..strokeCap = StrokeCap.round;
      canvas.drawLine(
        Offset(x, size.height * 0.22),
        Offset(x, size.height * 0.78),
        paint,
      );
    }
  }

  @override
  bool shouldRepaint(covariant VoiceWaveformPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.showPlayhead != showPlayhead ||
        oldDelegate.activeColor != activeColor ||
        oldDelegate.inactiveColor != inactiveColor ||
        oldDelegate.values != values;
  }
}
