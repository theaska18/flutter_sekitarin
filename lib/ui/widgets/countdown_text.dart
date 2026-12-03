import 'dart:async';

import 'package:flutter/material.dart';

import '../common.dart';

/// Live countdown chip ("⏳ 04:59") that refreshes itself every second and
/// changes colour as the negotiation deadline approaches.
class CountdownText extends StatefulWidget {
  const CountdownText({
    super.key,
    required this.expiresAt,
    this.style,
    this.onFinished,
  });

  final dynamic expiresAt;
  final TextStyle? style;
  final VoidCallback? onFinished;

  @override
  State<CountdownText> createState() => _CountdownTextState();
}

class _CountdownTextState extends State<CountdownText>
    with SingleTickerProviderStateMixin {
  Timer? _timer;
  bool _finished = false;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  )..repeat(reverse: true);

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (!_finished && negotiationCountdown(widget.expiresAt) == '00:00') {
        _finished = true;
        widget.onFinished?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    _pulse.dispose();
    super.dispose();
  }

  int get _remainingSeconds {
    final end = DateTime.tryParse('${widget.expiresAt ?? ''}')?.toLocal();
    if (end == null) return 0;
    final diff = end.difference(DateTime.now());
    return diff.isNegative ? 0 : diff.inSeconds;
  }

  @override
  Widget build(BuildContext context) {
    final label = negotiationCountdown(widget.expiresAt);
    if (label.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final remaining = _remainingSeconds;
    final Color color;
    final Color background;
    if (remaining <= 0) {
      color = scheme.error;
      background = scheme.error.withValues(alpha: 0.16);
    } else if (remaining <= 60) {
      color = scheme.error;
      background = scheme.error.withValues(alpha: 0.14);
    } else if (remaining <= 120) {
      color = const Color(0xFFEA580C);
      background = const Color(0xFFEA580C).withValues(alpha: 0.14);
    } else {
      color = const Color(0xFFB45309);
      background = const Color(0xFFB45309).withValues(alpha: 0.12);
    }

    Widget chip = Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
      decoration: BoxDecoration(
        color: background,
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(
            remaining <= 0 ? Icons.timer_off_outlined : Icons.hourglass_bottom,
            size: 14,
            color: color,
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: (widget.style ?? const TextStyle()).copyWith(
              fontSize: 13,
              fontWeight: FontWeight.w800,
              color: color,
            ),
          ),
        ],
      ),
    );

    if (remaining > 0 && remaining <= 60) {
      chip = FadeTransition(
        opacity: Tween<double>(begin: 0.55, end: 1).animate(_pulse),
        child: chip,
      );
    }
    return chip;
  }
}
