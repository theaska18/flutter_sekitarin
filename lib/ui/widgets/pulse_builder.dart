import 'package:fluent_ui/fluent_ui.dart';

/// Lightweight loop animation builder that respects TickerMode and the
/// platform reduce-motion setting. Hidden routes/tabs are muted automatically.
class PulseBuilder extends StatefulWidget {
  const PulseBuilder({
    super.key,
    required this.builder,
    this.enabled = true,
    this.reverse = true,
    this.duration = const Duration(milliseconds: 1200),
  });

  final Widget Function(BuildContext context, double t) builder;
  final bool enabled;
  final bool reverse;
  final Duration duration;

  @override
  State<PulseBuilder> createState() => _PulseBuilderState();
}

class _PulseBuilderState extends State<PulseBuilder>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: widget.duration,
    value: 1,
  );

  bool get _shouldAnimate =>
      widget.enabled &&
      (MediaQuery.maybeOf(context)?.disableAnimations ?? false) == false &&
      TickerMode.valuesOf(context).enabled;

  void _sync() {
    if (_shouldAnimate) {
      if (!_controller.isAnimating) {
        _controller.repeat(reverse: widget.reverse);
      }
    } else {
      _controller.stop();
      _controller.value = 1;
    }
  }

  void _scheduleSync() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _sync();
    });
  }

  @override
  void initState() {
    super.initState();
    _scheduleSync();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleSync();
  }

  @override
  void didUpdateWidget(covariant PulseBuilder oldWidget) {
    super.didUpdateWidget(oldWidget);
    _controller.duration = widget.duration;
    _scheduleSync();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) =>
          widget.builder(context, _shouldAnimate ? _controller.value : 0.5),
    );
  }
}
