import 'package:fluent_ui/fluent_ui.dart';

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
      return SizedBox(
        width: size,
        height: size,
        child: CustomPaint(painter: _SideBikePainter(color)),
      );
    }
    if (value.contains('kurir') || value.contains('courier')) {
      return Icon(FluentIcons.delivery_truck, size: size, color: color);
    }
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(painter: _SideCarPainter(color)),
    );
  }
}

class _SideBikePainter extends CustomPainter {
  const _SideBikePainter(this.color);

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final scale = size.width / 24.0;
    canvas.save();
    canvas.scale(scale);
    final stroke = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.9
      ..strokeCap = StrokeCap.round
      ..isAntiAlias = true;
    final fill = Paint()
      ..color = color
      ..style = PaintingStyle.fill
      ..isAntiAlias = true;
    canvas.drawCircle(const Offset(6.2, 16.8), 3.0, stroke);
    canvas.drawCircle(const Offset(17.8, 16.8), 3.0, stroke);
    final body = Path()
      ..moveTo(6.2, 16.8)
      ..lineTo(9.6, 11.6)
      ..lineTo(14.4, 11.6)
      ..lineTo(17.8, 16.8)
      ..moveTo(9.6, 11.6)
      ..lineTo(12.2, 16.2)
      ..lineTo(15.0, 11.6);
    canvas.drawPath(body, stroke);
    canvas.drawRRect(
      RRect.fromLTRBR(12.4, 8.0, 17.4, 11.6, const Radius.circular(1.2)),
      fill,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _SideBikePainter oldDelegate) =>
      oldDelegate.color != color;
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
