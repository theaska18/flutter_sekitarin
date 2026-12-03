import 'dart:async';

import 'package:flutter/material.dart';

import '../common.dart';

/// Live "⏳ 04:59" countdown that refreshes itself every second, independent of
/// parent rebuilds. Calls [onFinished] once when the deadline is reached.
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

class _CountdownTextState extends State<CountdownText> {
  Timer? _timer;
  bool _finished = false;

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
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final label = negotiationCountdown(widget.expiresAt);
    if (label.isEmpty) return const SizedBox.shrink();
    final expired = label == '00:00';
    return Text(
      '⏳ $label',
      style: (widget.style ?? const TextStyle()).copyWith(
        fontSize: widget.style?.fontSize ?? 11,
        fontWeight: FontWeight.w700,
        color: expired
            ? Theme.of(context).colorScheme.error
            : const Color(0xFFB45309),
      ),
    );
  }
}
