import 'dart:typed_data';
import 'dart:ui' as ui;
import 'package:fluent_ui/fluent_ui.dart';



/// Subtle WhatsApp/Telegram-style doodle wallpaper behind the app.
/// The doodles are pre-rendered once to a small tiled image and painted as a
/// repeating GPU shader, so scrolling never repaints vector paths.
class ChatWallpaper extends StatefulWidget {
  const ChatWallpaper({super.key, required this.child});

  final Widget child;

  @override
  State<ChatWallpaper> createState() => _ChatWallpaperState();
}

class _ChatWallpaperState extends State<ChatWallpaper> {
  ui.Image? _tile;
  bool _dark = true;
  Color? _tileColor;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final theme = FluentTheme.of(context);
    final scheme = _schemeOf(context);
    final dark = theme.brightness == Brightness.dark;
    final color = dark
        ? scheme.onSurfaceVariant.withValues(alpha: 0.075)
        : scheme.onSurfaceVariant.withValues(alpha: 0.085);
    if (_tile == null || _dark != dark || _tileColor != color) {
      _dark = dark;
      _tileColor = color;
      _buildTile(color);
    }
  }

  Future<void> _buildTile(Color color) async {
    final recorder = ui.PictureRecorder();
    final canvas = Canvas(recorder);
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.25
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    final drawer = _ChatWallpaperPainter(color: color);
    final centers = [
      const Offset(69, 66),
      const Offset(207, 66),
      const Offset(40, 198),
      const Offset(178, 198),
    ];
    for (var i = 0; i < centers.length; i++) {
      canvas.save();
      canvas.translate(centers[i].dx, centers[i].dy);
      canvas.rotate((i - 1.5) * 0.035);
      canvas.scale(0.8);
      drawer._drawDoodle(canvas, paint, i);
      canvas.restore();
    }
    final picture = recorder.endRecording();
    try {
      final image = await picture.toImage(276, 264);
      if (!mounted) {
        image.dispose();
        return;
      }
      final old = _tile;
      setState(() => _tile = image);
      old?.dispose();
    } catch (_) {
      // Fallback: plain surface.
    }
  }

  @override
  void dispose() {
    _tile?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _schemeOf(context);
    final base = Color.alphaBlend(
      scheme.primary.withValues(alpha: _dark ? 0.018 : 0.025),
      scheme.surface,
    );
    return ColoredBox(
      color: base,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (_tile != null)
            RepaintBoundary(
              child: IgnorePointer(
                child: CustomPaint(
                  painter: _TilePainter(_tile!),
                ),
              ),
            ),
          widget.child,
        ],
      ),
    );
  }
}

class _TilePainter extends CustomPainter {
  _TilePainter(this.image);

  final ui.Image image;

  @override
  void paint(Canvas canvas, Size size) {
    final matrix = Float64List.fromList(<double>[
      1, 0, 0, 0,
      0, 1, 0, 0,
      0, 0, 1, 0,
      0, 0, 0, 1,
    ]);
    final shader = ui.ImageShader(
      image,
      TileMode.repeated,
      TileMode.repeated,
      matrix,
    );
    final paint = Paint()..shader = shader;
    canvas.drawRect(Offset.zero & size, paint);
  }

  @override
  bool shouldRepaint(covariant _TilePainter oldDelegate) =>
      oldDelegate.image != image;
}

class _ChatWallpaperPainter extends CustomPainter {
  _ChatWallpaperPainter({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {}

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
      ..cubicTo(-13, 6, -15, -2, -15, -8)
      ..arcToPoint(const Offset(15, -8), radius: const Radius.circular(15))
      ..cubicTo(15, -2, 13, 6, 0, 20);
    canvas.drawPath(pin, paint);
    canvas.drawCircle(const Offset(0, -7), 5.5, paint);
  }

  void _drawPaperPlane(Canvas canvas, Paint paint) {
    final plane = Path()
      ..moveTo(-19, -4)
      ..lineTo(19, -12)
      ..lineTo(6, 15)
      ..lineTo(-1, 3)
      ..close();
    canvas.drawPath(plane, paint);
    canvas.drawLine(const Offset(-1, 3), const Offset(19, -12), paint);
  }

  void _drawHeart(Canvas canvas, Paint paint) {
    final heart = Path()
      ..moveTo(0, 14)
      ..cubicTo(-22, 0, -18, -15, -7, -12)
      ..cubicTo(-2, -11, 0, -7, 0, -5)
      ..cubicTo(0, -7, 2, -11, 7, -12)
      ..cubicTo(18, -15, 22, 0, 0, 14);
    canvas.drawPath(heart, paint);
  }

  void _drawStar(Canvas canvas, Paint paint) {
    final star = Path();
    for (var i = 0; i < 10; i++) {
      final angle = -1.5708 + i * 0.6283;
      final radius = i.isEven ? 17.0 : 7.5;
      final point = Offset(
        radius * _cos(angle),
        radius * _sin(angle),
      );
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
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-15, -8, 30, 26),
        const Radius.circular(4),
      ),
      paint,
    );
    final handle = Path()
      ..moveTo(-7, -8)
      ..cubicTo(-7, -20, 7, -20, 7, -8);
    canvas.drawPath(handle, paint);
  }

  void _drawCoffeeCup(Canvas canvas, Paint paint) {
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        const Rect.fromLTWH(-13, -5, 24, 20),
        const Radius.circular(4),
      ),
      paint,
    );
    final handle = Path()
      ..moveTo(11, -1)
      ..cubicTo(22, -1, 22, 11, 11, 11);
    canvas.drawPath(handle, paint);
    canvas.drawLine(const Offset(-17, 18), const Offset(15, 18), paint);
    for (final dx in [-7.0, 0.0, 7.0]) {
      final steam = Path()
        ..moveTo(dx, -10)
        ..cubicTo(dx - 3, -14, dx + 3, -16, dx, -21);
      canvas.drawPath(steam, paint);
    }
  }

  double _cos(double value) => _sin(value + 1.5707963);

  double _sin(double value) {
    // Lightweight sine approximation (accurate enough for small doodles).
    const pi = 3.141592653589793;
    var x = value;
    while (x > pi) {
      x -= 2 * pi;
    }
    while (x < -pi) {
      x += 2 * pi;
    }
    final x2 = x * x;
    return x * (1 - x2 / 6 + x2 * x2 / 120 - x2 * x2 * x2 / 5040);
  }

  @override
  bool shouldRepaint(covariant _ChatWallpaperPainter oldDelegate) =>
      oldDelegate.color != color;
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context);
  final FluentThemeData _t;
  Color get primary => _t.accentColor.normal;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
}

_Cs _schemeOf(BuildContext context) => _Cs(context);
