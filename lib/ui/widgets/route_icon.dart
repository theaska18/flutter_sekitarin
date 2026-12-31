import 'package:fluent_ui/fluent_ui.dart';

/// Turn-arrow route icon (directions/route), drawn with a clean stroke.
class RouteArrowIcon extends StatelessWidget {
  const RouteArrowIcon({super.key, this.size = 18, this.color});

  final double size;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? IconTheme.of(context).color ?? Colors.white;
    return CustomPaint(
      size: Size.square(size),
      painter: _RouteArrowPainter(tint),
    );
  }
}

class _RouteArrowPainter extends CustomPainter {
  const _RouteArrowPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final s = size.width / 24.0;
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.4 * s
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final path = Path()
      ..moveTo(7 * s, 21 * s)
      ..lineTo(7 * s, 12 * s)
      ..quadraticBezierTo(7 * s, 8.5 * s, 10.5 * s, 8.5 * s)
      ..lineTo(18 * s, 8.5 * s);
    canvas.drawPath(path, stroke);
    final head = Path()
      ..moveTo(15.2 * s, 5.2 * s)
      ..lineTo(18.8 * s, 8.5 * s)
      ..lineTo(15.2 * s, 11.8 * s);
    canvas.drawPath(head, stroke);
  }

  @override
  bool shouldRepaint(covariant _RouteArrowPainter oldDelegate) =>
      oldDelegate.color != color;
}
