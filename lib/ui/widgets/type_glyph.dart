import 'package:fluent_ui/fluent_ui.dart';

import '../common.dart';
import '../theme.dart';

/// Business/account type glyph. Uses Fluent icons for everything, with a custom
/// Fluent-style motorbike line icon for `driver_motor` (FluentIcons has no
/// motorcycle glyph).
class TypeGlyph extends StatelessWidget {
  const TypeGlyph({
    super.key,
    required this.type,
    this.size = 20,
    this.color,
    this.shadows,
  });

  final String? type;
  final double size;
  final Color? color;
  final List<Shadow>? shadows;

  static bool usesMotorbike(String? type) => type == 'driver_motor';

  @override
  Widget build(BuildContext context) {
    if (!usesMotorbike(type)) {
      return Icon(typeIcon(type), size: size, color: color, shadows: shadows);
    }
    final resolved = color ?? context.sekitar.info;
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MotorbikeGlyphPainter(color: resolved),
      ),
    );
  }
}

class _MotorbikeGlyphPainter extends CustomPainter {
  const _MotorbikeGlyphPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24;
    canvas.save();
    canvas.scale(scale);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill;

    // Wheels.
    canvas.drawCircle(const Offset(5.8, 16.4), 2.8, stroke);
    canvas.drawCircle(const Offset(18.2, 16.4), 2.8, stroke);

    // Scooter/motorbike body & seat.
    final body = Path()
      ..moveTo(8.2, 15.7)
      ..lineTo(8.7, 12.0)
      ..quadraticBezierTo(9.0, 10.4, 10.7, 10.4)
      ..lineTo(13.3, 10.4)
      ..quadraticBezierTo(14.7, 10.4, 15.4, 11.7)
      ..lineTo(16.4, 13.8)
      ..lineTo(13.7, 15.7)
      ..close();
    canvas.drawPath(body, fill);

    // Front fork and handlebar.
    final fork = Path()
      ..moveTo(15.7, 12.7)
      ..lineTo(17.2, 8.3)
      ..lineTo(19.6, 8.3);
    canvas.drawPath(fork, stroke);

    // Headlight.
    canvas.drawCircle(const Offset(19.8, 10.7), 0.95, fill);

    // Rear rack / tail light.
    canvas.drawLine(const Offset(4.2, 11.7), const Offset(7.8, 11.7), stroke);

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _MotorbikeGlyphPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}
