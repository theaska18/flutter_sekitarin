import 'dart:async';

import 'package:flutter/material.dart';

import '../common.dart';
import '../theme.dart';

/// Single 1-second ticker shared by every countdown on screen. Previously each
/// chip owned a `Timer.periodic`, so a list with 20 orders woke up 20 times a
/// second; now there is one timer no matter how many chips are visible.
class _CountdownClock {
  static final ValueNotifier<int> tick = ValueNotifier<int>(0);
  static Timer? _timer;
  static int _users = 0;

  static void attach() {
    _users++;
    _timer ??= Timer.periodic(const Duration(seconds: 1), (_) {
      tick.value = (tick.value + 1) % 1000000;
    });
  }

  static void detach() {
    if (_users > 0) _users--;
    if (_users == 0) {
      _timer?.cancel();
      _timer = null;
    }
  }
}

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
  bool _finished = false;
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 700),
  );

  @override
  void initState() {
    super.initState();
    _CountdownClock.attach();
  }

  @override
  void didUpdateWidget(covariant CountdownText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ('${oldWidget.expiresAt}' != '${widget.expiresAt}') {
      _finished = false;
    }
  }

  @override
  void dispose() {
    _CountdownClock.detach();
    _pulse.dispose();
    super.dispose();
  }

  int get _remainingSeconds {
    final end = DateTime.tryParse('${widget.expiresAt ?? ''}')?.toLocal();
    if (end == null) return 0;
    final diff = end.difference(DateTime.now());
    return diff.isNegative ? 0 : diff.inSeconds;
  }

  /// The pulse only runs during the last minute, so an idle countdown does not
  /// keep the engine at 60 fps.
  void _syncPulse(int remaining) {
    final urgent = remaining > 0 && remaining <= 60;
    if (urgent && !_pulse.isAnimating) {
      _pulse.repeat(reverse: true);
    } else if (!urgent && _pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final label = negotiationCountdown(widget.expiresAt);
    if (label.isEmpty) return const SizedBox.shrink();
    return ValueListenableBuilder<int>(
      valueListenable: _CountdownClock.tick,
      builder: (context, _, __) => _buildChip(context),
    );
  }

  Widget _buildChip(BuildContext context) {
    final label = negotiationCountdown(widget.expiresAt);
    if (label.isEmpty) return const SizedBox.shrink();
    final scheme = Theme.of(context).colorScheme;
    final remaining = _remainingSeconds;
    _syncPulse(remaining);
    if (!_finished && remaining <= 0) {
      _finished = true;
      final callback = widget.onFinished;
      if (callback != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) callback();
        });
      }
    }

    final Color color;
    final Color background;
    if (remaining <= 0) {
      color = scheme.error;
      background = scheme.error.withValues(alpha: 0.16);
    } else if (remaining <= 60) {
      color = scheme.error;
      background = scheme.error.withValues(alpha: 0.14);
    } else if (remaining <= 120) {
      color = context.sekitar.warningStrong;
      background = context.sekitar.warningStrong.withValues(alpha: 0.14);
    } else {
      color = context.sekitar.warning;
      background = context.sekitar.warning.withValues(alpha: 0.12);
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

/// Live "Sisa hh:mm:ss" label driven by the shared 1-second ticker. Used where
/// a long-lived deadline (business activation window) must keep counting down
/// without waking one timer per row.
class LiveTimeRemaining extends StatefulWidget {
  const LiveTimeRemaining({
    super.key,
    required this.expiresAt,
    this.style,
    this.onExpired,
    this.compact = false,
    this.prefix = true,
  });

  final dynamic expiresAt;
  final TextStyle? style;
  final VoidCallback? onExpired;

  /// Coarse label without ticking seconds ("Sisa 21 j"), for long windows.
  final bool compact;

  /// Whether the compact label keeps the "Sisa" prefix.
  final bool prefix;

  @override
  State<LiveTimeRemaining> createState() => _LiveTimeRemainingState();
}

class _LiveTimeRemainingState extends State<LiveTimeRemaining> {
  bool _notified = false;

  @override
  void initState() {
    super.initState();
    _CountdownClock.attach();
  }

  @override
  void didUpdateWidget(covariant LiveTimeRemaining oldWidget) {
    super.didUpdateWidget(oldWidget);
    if ('${oldWidget.expiresAt}' != '${widget.expiresAt}') {
      _notified = false;
    }
  }

  @override
  void dispose() {
    _CountdownClock.detach();
    super.dispose();
  }

  bool get _expired {
    final end = DateTime.tryParse('${widget.expiresAt ?? ''}')?.toLocal();
    if (end == null) return false;
    return end.difference(DateTime.now()).isNegative;
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return ValueListenableBuilder<int>(
      valueListenable: _CountdownClock.tick,
      builder: (context, _, __) {
        final label = !widget.compact
            ? timeRemaining(widget.expiresAt)
            : widget.prefix
                ? timeRemainingShort(widget.expiresAt)
                : timeRemainingValue(widget.expiresAt);
        if (label.isEmpty) return const SizedBox.shrink();
        if (_expired && !_notified) {
          _notified = true;
          final callback = widget.onExpired;
          if (callback != null) {
            WidgetsBinding.instance.addPostFrameCallback((_) {
              if (mounted) callback();
            });
          }
        }
        return Text(
          label,
          style: (widget.style ?? const TextStyle()).copyWith(
            color: _expired ? scheme.error : widget.style?.color,
          ),
        );
      },
    );
  }
}
