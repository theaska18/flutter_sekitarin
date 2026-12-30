import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;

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
      ..moveTo(2.2, 15.2)
      ..quadraticBezierTo(2.6, 13.1, 5.0, 12.5)
      ..quadraticBezierTo(6.1, 10.4, 7.4, 8.5)
      ..quadraticBezierTo(8.1, 7.4, 9.5, 7.4)
      ..lineTo(14.4, 7.4)
      ..quadraticBezierTo(16.0, 7.4, 17.0, 8.7)
      ..quadraticBezierTo(18.5, 10.6, 19.3, 12.4)
      ..quadraticBezierTo(21.2, 13.0, 21.6, 15.2)
      ..quadraticBezierTo(21.7, 16.1, 21.2, 16.3)
      ..lineTo(2.6, 16.3)
      ..quadraticBezierTo(2.1, 16.1, 2.2, 15.2)
      ..close();

    final windows = Path()
      ..addRRect(
        RRect.fromLTRBR(8.9, 8.9, 12.1, 12.0, const Radius.circular(0.9)),
      )
      ..addRRect(
        RRect.fromLTRBR(12.7, 8.9, 15.5, 12.0, const Radius.circular(0.9)),
      );

    final silhouette = Path.combine(PathOperation.difference, body, windows);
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
