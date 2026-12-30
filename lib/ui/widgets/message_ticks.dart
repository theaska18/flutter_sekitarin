import 'package:fluent_ui/fluent_ui.dart';

/// Read-receipt ticks used by chat bubbles and the chat list.
///
/// - pending: clock
/// - failed: error badge
/// - sent: one check
/// - delivered: two overlapping checks in the neutral meta colour
/// - read: two overlapping checks in blue
class MessageTicks extends StatelessWidget {
  const MessageTicks({
    super.key,
    this.pending = false,
    this.failed = false,
    this.delivered = false,
    this.read = false,
    required this.color,
    this.errorColor,
    this.size = 12,
    this.readColor = readBlue,
  });

  static const Color readBlue = Color(0xFF38BDF8);

  final bool pending;
  final bool failed;
  final bool delivered;
  final bool read;
  final Color color;
  final Color? errorColor;
  final Color readColor;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (failed) {
      return Icon(
        FluentIcons.error_badge,
        size: size,
        color: errorColor ?? color,
      );
    }
    if (pending) {
      return Icon(FluentIcons.clock, size: size, color: color);
    }
    if (read || delivered) {
      final tickColor = read ? readColor : color;
      return SizedBox(
        width: size * 1.45,
        height: size,
        child: Stack(
          clipBehavior: Clip.none,
          children: [
            Positioned(
              left: 0,
              top: 0,
              child: Icon(FluentIcons.check_mark, size: size, color: tickColor),
            ),
            Positioned(
              left: size * 0.42,
              top: 0,
              child: Icon(FluentIcons.check_mark, size: size, color: tickColor),
            ),
          ],
        ),
      );
    }
    return Icon(FluentIcons.check_mark, size: size, color: color);
  }
}
