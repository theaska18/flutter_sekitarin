import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

/// Subtle WhatsApp/Telegram-style doodle wallpaper behind the app.
/// Drawn with lightweight vector strokes so it works in both themes without
/// image assets or extra memory. Vertical scroll movements move the pattern
/// with the list (with a slight parallax) via a repaint-only ValueNotifier.
class ChatWallpaper extends StatefulWidget {
  const ChatWallpaper({super.key, required this.child});

  final Widget child;

  @override
  State<ChatWallpaper> createState() => _ChatWallpaperState();
}

class _ChatWallpaperState extends State<ChatWallpaper> {
  final ValueNotifier<double> _scrollY = ValueNotifier<double>(0);
  static const double _followFactor = 0.9;

  @override
  void dispose() {
    _scrollY.dispose();
    super.dispose();
  }

  bool _onScroll(ScrollNotification notification) {
    if (notification.metrics.axis != Axis.vertical) return false;
    if (notification is ScrollUpdateNotification) {
      final delta = notification.scrollDelta;
      if (delta != null && delta != 0) {
        // Content scrolling down means the viewport moves up over it.
        _scrollY.value -= delta * _followFactor;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final color = dark
        ? theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.14)
        : theme.colorScheme.onSurfaceVariant.withValues(alpha: 0.125);
    final base = Color.alphaBlend(
      theme.colorScheme.primary.withValues(alpha: dark ? 0.045 : 0.03),
      theme.colorScheme.surface,
    );
    return NotificationListener<ScrollNotification>(
      onNotification: _onScroll,
      child: ColoredBox(
        color: base,
        child: Stack(
          fit: StackFit.expand,
          children: [
            RepaintBoundary(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _ChatWallpaperPainter(
                    color: color,
                    dark: dark,
                    scrollY: _scrollY,
                  ),
                ),
              ),
            ),
            widget.child,
          ],
        ),
      ),
    );
  }
}

class _ChatWallpaperPainter extends CustomPainter {
  _ChatWallpaperPainter({
    required this.color,
    required this.dark,
    required this.scrollY,
  }) : super(repaint: scrollY);

  final Color color;
  final bool dark;
  final ValueListenable<double> scrollY;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    const cellWidth = 138.0;
    const cellHeight = 132.0;
    const iconCount = 7;
    const margin = 36.0;
    final shiftY = scrollY.value;
    final firstRow = ((-margin - shiftY) / cellHeight).floor();
    final lastRow = ((size.height + margin - shiftY) / cellHeight).ceil();
    for (var row = firstRow; row <= lastRow; row++) {
      final y = row * cellHeight + shiftY;
      final offset = row.isEven ? -36.0 : 26.0;
      var col = 0;
      for (double x = offset; x < size.width + 44; x += cellWidth) {
        final index = (row * 3 + col * 5) % iconCount;
        final scale = 0.76 + ((row + col) % 3) * 0.055;
        final angle = (((row * 7 + col * 11) % 9) - 4) * 0.035;
        canvas.save();
        canvas.translate(x, y);
        canvas.rotate(angle);
        canvas.scale(scale);
        _drawDoodle(canvas, paint, index);
        canvas.restore();
        col++;
      }
    }
  }

  void _drawDoodle(Canvas canvas, Paint paint, int index) {
    switch (index) {
      case 0:
        _drawChatBubble(canvas, paint);
      case 1:
        _drawLocationPin(canvas, paint);
      case 2:
        _drawPaperPlane(canvas, paint);
      case 3:
        _drawHeart(canvas, paint);
      case 4:
        _drawStar(canvas, paint);
      case 5:
        _drawShoppingBag(canvas, paint);
      default:
        _drawCoffeeCup(canvas, paint);
    }
  }

  void _drawChatBubble(Canvas canvas, Paint paint) {
    final bubble = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-19, -15, 38, 27),
      const Radius.circular(9),
    );
    canvas.drawRRect(bubble, paint);
    final tail = Path()
      ..moveTo(-11, 12)
      ..lineTo(-15, 20)
      ..lineTo(-4, 12);
    canvas.drawPath(tail, paint);
    final dot = Paint()
      ..color = color
      ..style = PaintingStyle.fill;
    for (final dx in [-8.0, 0.0, 8.0]) {
      canvas.drawCircle(Offset(dx, -1.5), 1.7, dot);
    }
  }

  void _drawLocationPin(Canvas canvas, Paint paint) {
    final pin = Path()
      ..moveTo(0, 20)
      ..cubicTo(-4, 12, -14, 4, -14, -5)
      ..arcToPoint(
        const Offset(14, -5),
        radius: const Radius.circular(14),
        clockwise: true,
      )
      ..cubicTo(14, 4, 4, 12, 0, 20)
      ..close();
    canvas.drawPath(pin, paint);
    canvas.drawCircle(const Offset(0, -5), 4.5, paint);
  }

  void _drawPaperPlane(Canvas canvas, Paint paint) {
    final plane = Path()
      ..moveTo(-21, 2)
      ..lineTo(21, -14)
      ..lineTo(8, 19)
      ..lineTo(0, 7)
      ..close();
    canvas.drawPath(plane, paint);
    canvas.drawLine(const Offset(-21, 2), const Offset(0, 7), paint);
    canvas.drawLine(const Offset(0, 7), const Offset(8, 19), paint);
    canvas.drawLine(const Offset(0, 7), const Offset(21, -14), paint);
  }

  void _drawHeart(Canvas canvas, Paint paint) {
    final heart = Path()
      ..moveTo(0, 16)
      ..cubicTo(-26, -1, -18, -20, -5, -12)
      ..cubicTo(-2, -10, 0, -7, 0, -5)
      ..cubicTo(0, -7, 2, -10, 5, -12)
      ..cubicTo(18, -20, 26, -1, 0, 16)
      ..close();
    canvas.drawPath(heart, paint);
  }

  void _drawStar(Canvas canvas, Paint paint) {
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final radius = i.isEven ? 19.0 : 8.2;
      final angle = -math.pi / 2 + i * math.pi / 5;
      final point = Offset(math.cos(angle) * radius, math.sin(angle) * radius);
      if (i == 0) {
        star.moveTo(point.dx, point.dy);
      } else {
        star.lineTo(point.dx, point.dy);
      }
    }
    star.close();
    canvas.drawPath(star, paint);
  }

  void _drawShoppingBag(Canvas canvas, Paint paint) {
    final bag = RRect.fromRectAndRadius(
      const Rect.fromLTWH(-16, -7, 32, 27),
      const Radius.circular(4),
    );
    canvas.drawRRect(bag, paint);
    final handle = Path()
      ..moveTo(-8, -7)
      ..cubicTo(-8, -21, 8, -21, 8, -7);
    canvas.drawPath(handle, paint);
    canvas.drawLine(const Offset(-5, 4), const Offset(-5, 9), paint);
    canvas.drawLine(const Offset(5, 4), const Offset(5, 9), paint);
  }

  void _drawCoffeeCup(Canvas canvas, Paint paint) {
    final cup = Path()
      ..moveTo(-13, -5)
      ..lineTo(-10, 17)
      ..lineTo(10, 17)
      ..lineTo(13, -5)
      ..close();
    canvas.drawPath(cup, paint);
    final handle = Path()
      ..moveTo(12, 1)
      ..cubicTo(23, 1, 23, 13, 10, 12);
    canvas.drawPath(handle, paint);
    canvas.drawLine(const Offset(-17, 21), const Offset(17, 21), paint);
    final steam = Path()
      ..moveTo(-5, -12)
      ..cubicTo(-9, -16, -2, -20, -5, -24)
      ..moveTo(4, -12)
      ..cubicTo(0, -16, 7, -20, 4, -24);
    canvas.drawPath(steam, paint);
  }

  @override
  bool shouldRepaint(covariant _ChatWallpaperPainter oldDelegate) {
    return oldDelegate.color != color || oldDelegate.dark != dark;
  }
}
