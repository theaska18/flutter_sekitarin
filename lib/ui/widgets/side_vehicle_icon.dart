import 'package:flutter/material.dart';

/// Side-view vehicle glyph for moving order status indicators.
/// Car uses a small custom side silhouette because Material's directions_car
/// is a front view; motorcycle/courier already have side-view Material icons.
class SideVehicleIcon extends StatelessWidget {
  const SideVehicleIcon({
    super.key,
    required this.type,
    this.size = 16,
    required this.color,
  });

  final String type;
  final double size;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final value = type.toLowerCase();
    if (value.contains('motor')) {
      return Icon(Icons.two_wheeler, size: size, color: color);
    }
    if (value.contains('kurir') || value.contains('courier')) {
      return Icon(Icons.delivery_dining, size: size, color: color);
    }
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SideCarPainter(color)),
    );
  }
}

class _SideCarPainter extends CustomPainter {
  const _SideCarPainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale);
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;

    final body = Path()
      ..moveTo(2.4, 15.8)
      ..quadraticBezierTo(2.6, 13.4, 5.1, 12.9)
      ..lineTo(6.9, 8.7)
      ..quadraticBezierTo(7.6, 7.3, 9.3, 7.3)
      ..lineTo(14.7, 7.3)
      ..quadraticBezierTo(16.5, 7.3, 17.5, 8.6)
      ..lineTo(19.1, 12.8)
      ..quadraticBezierTo(21.2, 13.3, 21.4, 15.8)
      ..lineTo(21.4, 16.4)
      ..lineTo(2.4, 16.4)
      ..close();

    final windows = Path()
      ..addRRect(RRect.fromLTRBR(8.8, 8.8, 12.0, 12.1, const Radius.circular(0.9)))
      ..addRRect(RRect.fromLTRBR(12.8, 8.8, 15.7, 12.1, const Radius.circular(0.9)));

    final silhouette =
        Path.combine(PathOperation.difference, body, windows);
    canvas.drawPath(silhouette, fill);

    final wheelStroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..isAntiAlias = true;
    canvas.drawCircle(const Offset(7.3, 17.3), 2.6, wheelStroke);
    canvas.drawCircle(const Offset(17.1, 17.3), 2.6, wheelStroke);
    canvas.drawCircle(const Offset(7.3, 17.3), 0.7, fill);
    canvas.drawCircle(const Offset(17.1, 17.3), 0.7, fill);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SideCarPainter oldDelegate) =>
      oldDelegate.color != color;
}
