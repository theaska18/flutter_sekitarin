import 'package:fluent_ui/fluent_ui.dart';
import '../theme.dart';

/// Price label that gently pulses to draw attention to a new offer.
class PulsePrice extends StatefulWidget {
  const PulsePrice({
    super.key,
    required this.text,
    required this.style,
    this.active = true,
  });

  final String text;
  final TextStyle style;
  final bool active;

  @override
  State<PulsePrice> createState() => _PulsePriceState();
}

class _PulsePriceState extends State<PulsePrice>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void initState() {
    super.initState();
    _sync();
  }

  @override
  void didUpdateWidget(covariant PulsePrice oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.active != widget.active) _sync();
  }

  void _sync() {
    if (widget.active && !_controller.isAnimating) {
      _controller.repeat(reverse: true);
    } else if (!widget.active && _controller.isAnimating) {
      _controller.stop();
      _controller.value = 0;
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) {
      return Text(widget.text, style: widget.style);
    }
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, child) {
        final t = _controller.value;
        return Transform.scale(
          scale: 1 + 0.16 * t,
          alignment: Alignment.centerRight,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 1),
            decoration: BoxDecoration(
              color: context.sekitar.warningBright.withValues(
                alpha: 0.10 + 0.10 * t,
              ),
              borderRadius: BorderRadius.circular(8),
            ),
            child: child,
          ),
        );
      },
      child: Text(widget.text, style: widget.style),
    );
  }
}
