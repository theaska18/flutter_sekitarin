import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:apivideo_live_stream/apivideo_live_stream.dart';
import 'package:flutter/services.dart';
import 'package:native_device_orientation/native_device_orientation.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_network_image.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

class LiveAvatar extends StatelessWidget {
  const LiveAvatar({
    super.key,
    required this.host,
    this.radius = 18,
  });

  final Map<String, dynamic>? host;
  final double radius;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final avatarId = host?['avatar_media_id'];
    final token = context.read<AuthStore>().api.accessToken;
    final name = '${host?['display_name'] ?? 'Live'}'.trim();
    final initial = name.isNotEmpty ? name.characters.first.toUpperCase() : 'L';
    return ClipOval(
      child: SizedBox(
        width: radius * 2,
        height: radius * 2,
        child: avatarId is int && avatarId > 0
            ? AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$avatarId'),
                headers: token == null || token.isEmpty
                    ? null
                    : {'Authorization': 'Bearer $token'},
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: (radius * 3).round(),
              )
            : Container(
                color: scheme.primaryContainer,
                alignment: Alignment.center,
                child: Text(
                  initial,
                  style: TextStyle(
                    fontSize: radius * 0.85,
                    fontWeight: FontWeight.w800,
                    color: scheme.onPrimaryContainer,
                  ),
                ),
              ),
      ),
    );
  }
}

class LiveProfileRing extends StatelessWidget {
  const LiveProfileRing({
    super.key,
    required this.child,
    this.onTap,
    this.label,
    this.size = 66,
  });

  final Widget child;
  final VoidCallback? onTap;
  final String? label;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final frame = SizedBox(
      width: size,
      height: size,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.center,
        children: [
          Container(
            width: size,
            height: size,
            padding: const EdgeInsets.all(2.5),
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [context.sekitar.accent, context.sekitar.warningBright],
              ),
            ),
            child: Container(
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: scheme.surface,
              ),
              padding: const EdgeInsets.all(2.5),
              child: Center(child: child),
            ),
          ),
          Positioned(
            bottom: -2,
            child: Container(
              padding: const EdgeInsets.all(1.2),
              decoration: BoxDecoration(
                color: scheme.surface,
                borderRadius: BorderRadius.circular(7),
              ),
              child: const LiveBadge(compact: true),
            ),
          ),
        ],
      ),
    );
    final tappable = onTap == null
        ? frame
        : Tooltip(
            message: label ?? '',
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onTap: onTap,
              child: frame,
            ),
          );
    return Semantics(
      button: onTap != null,
      label: label,
      child: tappable,
    );
  }
}

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 6 : 8,
        vertical: compact ? 2 : 3,
      ),
      decoration: BoxDecoration(
        color: context.sekitar.accent,
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'LIVE',
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 9.5 : 10.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
      ),
    );
  }
}

class LiveLikeButton extends StatefulWidget {
  const LiveLikeButton({
    super.key,
    required this.count,
    required this.onTap,
    this.size = 48,
    this.showCount = true,
  });

  final int count;
  final VoidCallback onTap;
  final double size;
  final bool showCount;

  @override
  State<LiveLikeButton> createState() => _LiveLikeButtonState();
}

class _LiveLikeButtonState extends State<LiveLikeButton> {
  bool _pulsing = false;
  Timer? _pulseTimer;

  @override
  void dispose() {
    _pulseTimer?.cancel();
    super.dispose();
  }

  void _handleTap() {
    widget.onTap();
    _pulseTimer?.cancel();
    if (mounted) setState(() => _pulsing = true);
    _pulseTimer = Timer(const Duration(milliseconds: 140), () {
      if (mounted) setState(() => _pulsing = false);
    });
  }

  @override
  Widget build(BuildContext context) {
    final label = widget.showCount
        ? '${UiText.t(context, 'Suka')} · ${widget.count}'
        : UiText.t(context, 'Suka');
    final circle = widget.size;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Tooltip(
          message: label,
          excludeFromSemantics: true,
          child: Semantics(
            button: true,
            label: label,
            excludeSemantics: true,
            child: Material(
              color: Colors.black.withValues(alpha: 0.55),
              shape: const CircleBorder(),
              child: InkWell(
                customBorder: const CircleBorder(),
                onTap: _handleTap,
                child: SizedBox(
                  width: circle,
                  height: circle,
                  child: Center(
                    child: AnimatedScale(
                      scale: _pulsing ? 1.28 : 1.0,
                      duration: const Duration(milliseconds: 110),
                      child: Icon(
                        Icons.favorite,
                        color: context.sekitar.accent,
                        size: circle * 0.52,
                        shadows: const [
                          Shadow(color: Colors.black54, blurRadius: 4),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        if (widget.showCount) ...[
          const SizedBox(height: 4),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Text(
              '${widget.count}',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12,
                fontWeight: FontWeight.w800,
              ),
            ),
          ),
        ],
      ],
    );
  }
}

class LiveLikeOverlayController {
  _LiveLikeOverlayState? _state;

  void addHeart() => _state?.addHeart();
}

class LiveLikeOverlay extends StatefulWidget {
  const LiveLikeOverlay({
    super.key,
    required this.controller,
    this.startBottom = 40,
    this.startRight = 34,
  });

  final LiveLikeOverlayController controller;
  final double startBottom;
  final double startRight;

  @override
  State<LiveLikeOverlay> createState() => _LiveLikeOverlayState();
}

class _HeartParticle {
  _HeartParticle({
    required this.id,
    required this.drift,
    required this.size,
    required this.rotation,
    required this.phase,
    required this.riseFactor,
    required this.duration,
    required this.color,
  });

  final int id;
  final double drift;
  final double size;
  final double rotation;
  final double phase;
  final double riseFactor;
  final Duration duration;
  final Color color;
}

class _LiveLikeOverlayState extends State<LiveLikeOverlay> {
  List<Color> get _colors => [
        context.sekitar.accent,
        context.sekitar.accent,
        context.sekitar.accent,
        context.sekitar.accent,
      ];
  final math.Random _random = math.Random();
  final List<_HeartParticle> _hearts = [];
  int _nextId = 0;

  @override
  void initState() {
    super.initState();
    widget.controller._state = this;
  }

  @override
  void didUpdateWidget(covariant LiveLikeOverlay oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.controller != widget.controller) {
      if (identical(oldWidget.controller._state, this)) {
        oldWidget.controller._state = null;
      }
      widget.controller._state = this;
    }
  }

  @override
  void dispose() {
    if (identical(widget.controller._state, this)) {
      widget.controller._state = null;
    }
    super.dispose();
  }

  void addHeart() {
    if (!mounted) return;
    setState(() {
      _hearts.add(_HeartParticle(
        id: _nextId++,
        drift: -16 - _random.nextDouble() * 72,
        size: 18 + _random.nextDouble() * 16,
        rotation: (_random.nextDouble() - 0.5) * 0.55,
        phase: _random.nextDouble() * math.pi * 2,
        riseFactor: 0.7 + _random.nextDouble() * 0.45,
        duration: Duration(milliseconds: 880 + _random.nextInt(480)),
        color: _colors[_random.nextInt(_colors.length)],
      ));
      if (_hearts.length > 26) _hearts.removeAt(0);
    });
  }

  void _remove(int id) {
    if (!mounted) return;
    setState(() => _hearts.removeWhere((heart) => heart.id == id));
  }

  @override
  Widget build(BuildContext context) {
    return IgnorePointer(
      child: LayoutBuilder(
        builder: (context, constraints) {
          final width = constraints.maxWidth;
          final height = constraints.maxHeight;
          final bottomPad = MediaQuery.paddingOf(context).bottom;
          final startX = width - widget.startRight;
          final startY = height - bottomPad - widget.startBottom;
          final baseRise = height * 0.42;
          return Stack(
            clipBehavior: Clip.none,
            children: [
              for (final heart in _hearts)
                Positioned(
                  key: ValueKey<int>(heart.id),
                  left: 0,
                  top: 0,
                  child: TweenAnimationBuilder<double>(
                    tween: Tween<double>(begin: 0, end: 1),
                    duration: heart.duration,
                    curve: Curves.easeOutCubic,
                    onEnd: () => _remove(heart.id),
                    child: Icon(
                      Icons.favorite,
                      color: heart.color,
                      size: heart.size,
                      shadows: const [
                        Shadow(color: Colors.black38, blurRadius: 5),
                      ],
                    ),
                    builder: (context, t, child) {
                      final sway = math.sin(t * math.pi * 2 + heart.phase) * 12;
                      final x =
                          startX + heart.drift * t + sway - heart.size / 2;
                      final y = startY - baseRise * heart.riseFactor * t;
                      final opacity = t < 0.12
                          ? (t / 0.12).clamp(0.0, 1.0)
                          : t > 0.68
                              ? ((1 - t) / 0.32).clamp(0.0, 1.0)
                              : 1.0;
                      final scale = 0.55 +
                          0.75 *
                              Curves.easeOutBack
                                  .transform((t * 1.45).clamp(0.0, 1.0));
                      return Transform.translate(
                        offset: Offset(x, y),
                        child: Transform.rotate(
                          angle: heart.rotation * (1 - t),
                          child: Transform.scale(
                            scale: scale,
                            child: Opacity(opacity: opacity, child: child),
                          ),
                        ),
                      );
                    },
                  ),
                ),
            ],
          );
        },
      ),
    );
  }
}

String liveViewerLabel(BuildContext context, int count) {
  return '${UiText.t(context, 'Penonton')} $count';
}

String formatLiveDuration(int seconds, {bool alwaysHours = false}) {
  final total = seconds < 0 ? 0 : seconds;
  final h = total ~/ 3600;
  final m = (total % 3600) ~/ 60;
  final sec = total % 60;
  String two(int value) => value.toString().padLeft(2, '0');
  if (h > 0 || alwaysHours) return '${two(h)}:${two(m)}:${two(sec)}';
  return '${two(m)}:${two(sec)}';
}

/// Shows the live preview without cropping on wide/landscape screens.
/// The empty side areas display a blurred, frosted-glass copy of the video.
class LiveVideoStage extends StatelessWidget {
  const LiveVideoStage({
    super.key,
    required this.foreground,
    this.background,
    this.blurred = false,
  });

  final Widget foreground;
  final Widget? background;
  final bool blurred;

  @override
  Widget build(BuildContext context) {
    if (!blurred) {
      return SizedBox.expand(child: foreground);
    }
    return ColoredBox(
      color: Colors.black,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (background != null)
            Positioned.fill(
              child: ClipRect(
                child: ImageFiltered(
                  imageFilter: ImageFilter.blur(sigmaX: 28, sigmaY: 28),
                  child: Transform.scale(
                    scale: 1.2,
                    child: SizedBox.expand(child: background),
                  ),
                ),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.28),
                gradient: LinearGradient(
                  begin: Alignment.centerLeft,
                  end: Alignment.centerRight,
                  stops: const [0, 0.2, 0.8, 1],
                  colors: [
                    Colors.white.withValues(alpha: 0.10),
                    Colors.transparent,
                    Colors.transparent,
                    Colors.white.withValues(alpha: 0.10),
                  ],
                ),
              ),
            ),
          ),
          Positioned.fill(child: foreground),
        ],
      ),
    );
  }
}

class LiveDurationText extends StatefulWidget {
  const LiveDurationText({
    super.key,
    this.startedAt,
    this.endedSeconds,
    this.alwaysHours = false,
    this.style,
  });

  final DateTime? startedAt;
  final int? endedSeconds;
  final bool alwaysHours;
  final TextStyle? style;

  @override
  State<LiveDurationText> createState() => _LiveDurationTextState();
}

class _LiveDurationTextState extends State<LiveDurationText> {
  Timer? _timer;
  late DateTime _start;

  @override
  void initState() {
    super.initState();
    _start = widget.startedAt ?? DateTime.now();
    if (widget.endedSeconds == null) {
      _timer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
    }
  }

  @override
  void didUpdateWidget(covariant LiveDurationText oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.startedAt != widget.startedAt) {
      _start = widget.startedAt ?? DateTime.now();
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final seconds = widget.endedSeconds ??
        DateTime.now().difference(_start).inSeconds.clamp(0, 86400 * 24);
    return Text(
      formatLiveDuration(seconds, alwaysHours: widget.alwaysHours),
      style: widget.style,
    );
  }
}

class LiveCountdownText extends StatefulWidget {
  const LiveCountdownText({
    super.key,
    required this.endAt,
    this.style,
    this.onEnded,
  });

  final DateTime? endAt;
  final TextStyle? style;
  final VoidCallback? onEnded;

  @override
  State<LiveCountdownText> createState() => _LiveCountdownTextState();
}

class _LiveCountdownTextState extends State<LiveCountdownText> {
  Timer? _timer;
  bool _endedNotified = false;

  @override
  void initState() {
    super.initState();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() {});
      if (_remaining <= 0 && !_endedNotified) {
        _endedNotified = true;
        widget.onEnded?.call();
      }
    });
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  int get _remaining {
    final end = widget.endAt;
    if (end == null) return 0;
    return end.difference(DateTime.now()).inSeconds.clamp(0, 86400 * 7);
  }

  @override
  Widget build(BuildContext context) {
    return Text(formatLiveDuration(_remaining), style: widget.style);
  }
}

class LiveProductThumb extends StatelessWidget {
  const LiveProductThumb({super.key, required this.product, this.size = 44});

  final Map<String, dynamic> product;
  final double size;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final imageId = product['image_media_id'];
    final token = context.read<AuthStore>().api.accessToken;
    Widget placeholder = Container(
      color: scheme.primaryContainer,
      alignment: Alignment.center,
      child: Icon(
        product['kind'] == 'service'
            ? Icons.handyman_outlined
            : Icons.shopping_bag_outlined,
        size: size * 0.48,
        color: scheme.primary,
      ),
    );
    return ClipRRect(
      borderRadius: BorderRadius.circular(size * 0.22),
      child: SizedBox(
        width: size,
        height: size,
        child: imageId is int && imageId > 0
            ? AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
                headers: token == null || token.isEmpty
                    ? null
                    : {'Authorization': 'Bearer $token'},
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: (size * 2).round(),
              )
            : placeholder,
      ),
    );
  }
}

class LivePinnedProductCard extends StatelessWidget {
  const LivePinnedProductCard({
    super.key,
    required this.product,
    required this.label,
    this.onTap,
    this.trailing,
    this.flashSale,
  });

  final Map<String, dynamic> product;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;
  final Map<String, dynamic>? flashSale;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final activeFlash = flashSale != null &&
        flashSale!['active'] == true &&
        flashSale!['discount_price'] is num &&
        (flashSale!['discount_price'] as num) > 0;
    final price = activeFlash
        ? flashSale!['discount_price'] as num
        : ((product['discount_price'] as num?) ??
            (product['price'] as num? ?? 0));
    final original = product['price'] as num?;
    final hasDiscount = original != null && original > price;
    final stock = product['track_stock'] == true
        ? '${UiText.t(context, 'Stok')} ${(product['stock_quantity'] as num?)?.toInt() ?? 0}'
        : '';
    return Material(
      color: Colors.white.withValues(alpha: 0.96),
      borderRadius: BorderRadius.circular(14),
      clipBehavior: Clip.antiAlias,
      elevation: 2,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
          child: Row(
            children: [
              LiveProductThumb(product: product, size: 46),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      label,
                      style: TextStyle(
                        fontSize: 10.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                    Text(
                      '${product['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13.5,
                        fontWeight: FontWeight.w800,
                        color: Colors.black87,
                      ),
                    ),
                    const SizedBox(height: 1),
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            formatMoney(
                              '${product['currency'] ?? 'IDR'}',
                              price,
                            ),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: activeFlash
                                  ? context.sekitar.danger
                                  : scheme.primary,
                            ),
                          ),
                        ),
                        if (hasDiscount) ...[
                          const SizedBox(width: 5),
                          Text(
                            formatMoney(
                              '${product['currency'] ?? 'IDR'}',
                              original,
                            ),
                            style: const TextStyle(
                              fontSize: 11,
                              color: Colors.black45,
                              decoration: TextDecoration.lineThrough,
                            ),
                          ),
                        ],
                        if (stock.isNotEmpty) ...[
                          const SizedBox(width: 6),
                          Flexible(
                            child: Text(
                              stock,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 10,
                                color: Colors.black54,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    if (activeFlash)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Row(
                          children: [
                            Icon(
                              Icons.bolt_rounded,
                              size: 12,
                              color: context.sekitar.danger,
                            ),
                            const SizedBox(width: 2),
                            Text(
                              UiText.t(context, 'Flash sale'),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w900,
                                color: context.sekitar.danger,
                              ),
                            ),
                            const SizedBox(width: 4),
                            LiveCountdownText(
                              endAt: DateTime.tryParse(
                                '${flashSale!['ends_at'] ?? ''}',
                              )?.toLocal(),
                              style: TextStyle(
                                fontSize: 9.5,
                                fontWeight: FontWeight.w800,
                                color: context.sekitar.danger,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
              if (trailing != null) trailing!,
            ],
          ),
        ),
      ),
    );
  }
}

class LiveCommentList extends StatelessWidget {
  const LiveCommentList({
    super.key,
    required this.comments,
    this.recentOrders = const [],
    this.joinedCounts = const [],
    this.canModerate = false,
    this.onDeleteComment,
    this.expanded = false,
    this.padding = EdgeInsets.zero,
  });

  final List<Map<String, dynamic>> comments;
  final List<Map<String, dynamic>> recentOrders;
  final List<int> joinedCounts;
  final bool canModerate;
  final ValueChanged<Map<String, dynamic>>? onDeleteComment;
  final bool expanded;
  final EdgeInsetsGeometry padding;

  DateTime _parseTime(dynamic value) =>
      DateTime.tryParse('${value ?? ''}') ?? DateTime.now();

  @override
  Widget build(BuildContext context) {
    final entries = <Map<String, dynamic>>[];
    for (final comment in comments) {
      entries.add({
        'type': 'comment',
        'time': _parseTime(comment['created_at']),
        'data': comment,
      });
    }
    for (final order in recentOrders) {
      entries.add({
        'type': 'order',
        'time': _parseTime(order['created_at']),
        'data': order,
      });
    }
    for (final count in joinedCounts) {
      entries.add({
        'type': 'join',
        'time': DateTime.now(),
        'data': count,
      });
    }
    entries.sort(
        (a, b) => (a['time'] as DateTime).compareTo(b['time'] as DateTime));
    if (entries.isEmpty) {
      return Padding(
        padding: padding,
        child: Text(
          UiText.t(context, 'Belum ada komentar'),
          style: const TextStyle(
            color: Colors.white70,
            fontSize: 12.5,
            fontWeight: FontWeight.w500,
          ),
        ),
      );
    }
    return ListView.builder(
      padding: padding,
      reverse: true,
      shrinkWrap: !expanded,
      itemCount: entries.length > 30 ? 30 : entries.length,
      itemBuilder: (context, index) {
        final entry = entries[entries.length - 1 - index];
        final type = '${entry['type']}';
        if (type == 'order') {
          final order = Map<String, dynamic>.from(entry['data'] as Map);
          final name = '${order['customer_name'] ?? ''}'.trim().isEmpty
              ? UiText.t(context, 'Pelanggan')
              : '${order['customer_name']}';
          final total = formatMoney(
            '${order['currency'] ?? 'IDR'}',
            (order['total'] as num?) ?? 0,
          );
          return _LiveFeedRow(
            icon: Icons.shopping_bag_outlined,
            iconColor: context.sekitar.success,
            child: Text(
              '${UiText.t(context, '{0} baru saja order', [name])} · $total',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
        if (type == 'join') {
          return _LiveFeedRow(
            icon: Icons.person_add_alt_1,
            iconColor: context.sekitar.info,
            child: Text(
              UiText.t(context, '{0} penonton bergabung', ['${entry['data']}']),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 12.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
        final comment = Map<String, dynamic>.from(entry['data'] as Map);
        final sender = comment['sender'] is Map
            ? Map<String, dynamic>.from(comment['sender'] as Map)
            : <String, dynamic>{};
        final name = '${sender['display_name'] ?? ''}';
        final body = '${comment['body'] ?? ''}';
        final bubble = Container(
          padding: const EdgeInsets.fromLTRB(10, 6, 10, 7),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.54),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$name  ',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 12.5,
                  ),
                ),
                TextSpan(
                  text: body,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 12.5,
                    height: 1.25,
                  ),
                ),
              ],
            ),
          ),
        );
        return Padding(
          padding: const EdgeInsets.only(bottom: 5),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              LiveAvatar(host: sender, radius: 12),
              const SizedBox(width: 6),
              Flexible(
                child: canModerate && onDeleteComment != null
                    ? GestureDetector(
                        onLongPress: () => onDeleteComment!(comment),
                        child: bubble,
                      )
                    : bubble,
              ),
            ],
          ),
        );
      },
    );
  }
}

class _LiveFeedRow extends StatelessWidget {
  const _LiveFeedRow({
    required this.icon,
    required this.iconColor,
    required this.child,
  });

  final IconData icon;
  final Color iconColor;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.only(bottom: 5),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 22,
            height: 22,
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.55),
              shape: BoxShape.circle,
              border: Border.all(color: iconColor.withValues(alpha: 0.6)),
            ),
            child: Icon(icon, size: 12.5, color: iconColor),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Container(
              padding: const EdgeInsets.fromLTRB(10, 6, 10, 7),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.54),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.10)),
              ),
              child: child,
            ),
          ),
        ],
      ),
    );
  }
}

class LiveProductPickerSheet extends StatefulWidget {
  const LiveProductPickerSheet({
    super.key,
    required this.products,
    this.pinnedServiceId,
  });

  final List<Map<String, dynamic>> products;
  final int? pinnedServiceId;

  @override
  State<LiveProductPickerSheet> createState() => _LiveProductPickerSheetState();
}

class _LiveProductPickerSheetState extends State<LiveProductPickerSheet> {
  final TextEditingController _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final query = _query.trim().toLowerCase();
    final filtered = widget.products.where((product) {
      if (query.isEmpty) return true;
      final name = '${product['name'] ?? ''}'.toLowerCase();
      final description = '${product['description'] ?? ''}'.toLowerCase();
      return name.contains(query) || description.contains(query);
    }).toList();
    final height = MediaQuery.sizeOf(context).height;
    return SafeArea(
      top: false,
      child: Container(
        height: height * 0.78,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        padding:
            EdgeInsets.only(bottom: MediaQuery.viewInsetsOf(context).bottom),
        child: Column(
          children: [
            const SizedBox(height: 8),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.shopping_bag_outlined, color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${UiText.t(context, 'Produk live')} (${widget.products.length})',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: UiText.t(context, 'Tutup'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 2, 16, 8),
              child: TextField(
                controller: _search,
                onChanged: (value) => setState(() => _query = value),
                decoration: InputDecoration(
                  hintText: UiText.t(context, 'Cari produk…'),
                  prefixIcon: const Icon(Icons.search),
                  isDense: true,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(22),
                  ),
                ),
              ),
            ),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        UiText.t(context, 'Tidak ada produk'),
                        style: TextStyle(color: scheme.onSurfaceVariant),
                      ),
                    )
                  : ListView.separated(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 16),
                      itemCount: filtered.length,
                      separatorBuilder: (_, __) => const Divider(height: 1),
                      itemBuilder: (context, index) {
                        final p = filtered[index];
                        final id = p['service_id'];
                        final pinned = id == widget.pinnedServiceId;
                        final price = (p['discount_price'] as num?) ??
                            (p['price'] as num? ?? 0);
                        final original = p['price'] as num?;
                        final hasDiscount =
                            original != null && original > price;
                        final stock = p['track_stock'] == true
                            ? '${UiText.t(context, 'Stok')} ${(p['stock_quantity'] as num?)?.toInt() ?? 0}'
                            : '';
                        return ListTile(
                          contentPadding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 4,
                          ),
                          leading: LiveProductThumb(product: p, size: 46),
                          title: Text(
                            '${p['name'] ?? ''}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Row(
                              children: [
                                Flexible(
                                  child: Text(
                                    formatMoney(
                                      '${p['currency'] ?? 'IDR'}',
                                      price,
                                    ),
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.primary,
                                    ),
                                  ),
                                ),
                                if (hasDiscount) ...[
                                  const SizedBox(width: 5),
                                  Text(
                                    formatMoney(
                                      '${p['currency'] ?? 'IDR'}',
                                      original,
                                    ),
                                    style: const TextStyle(
                                      fontSize: 10.5,
                                      color: Colors.black45,
                                      decoration: TextDecoration.lineThrough,
                                    ),
                                  ),
                                ],
                                if (stock.isNotEmpty) ...[
                                  const SizedBox(width: 8),
                                  Flexible(
                                    child: Text(
                                      stock,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                          trailing: pinned
                              ? Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 4,
                                  ),
                                  decoration: BoxDecoration(
                                    color: scheme.primaryContainer,
                                    borderRadius: BorderRadius.circular(10),
                                  ),
                                  child: Text(
                                    UiText.t(context, 'Tersemat'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w800,
                                      color: scheme.primary,
                                    ),
                                  ),
                                )
                              : FilledButton.tonal(
                                  style: FilledButton.styleFrom(
                                    visualDensity: VisualDensity.compact,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                    ),
                                    minimumSize: const Size(0, 34),
                                  ),
                                  onPressed: () => Navigator.of(context).pop(p),
                                  child: Text(
                                    UiText.t(context, 'Sematkan'),
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                ),
                          onTap: () => Navigator.of(context).pop(p),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

Future<void> showLiveSummaryDialog(
  BuildContext context,
  Map<String, dynamic> live,
) {
  final duration = (live['duration_seconds'] as num?)?.toInt() ?? 0;
  final peak = (live['peak_viewer_count'] as num?)?.toInt() ?? 0;
  final orders = (live['order_count'] as num?)?.toInt() ?? 0;
  final likes = (live['like_count'] as num?)?.toInt() ?? 0;
  final gmv = (live['gmv'] as num?) ?? 0;
  final currency = '${live['currency'] ?? 'IDR'}';
  final host = live['host'] is Map
      ? Map<String, dynamic>.from(live['host'] as Map)
      : <String, dynamic>{};
  final isPersonal = '${host['type_code'] ?? ''}' == 'personal';
  Widget row(IconData icon, String label, String value) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 19, color: Theme.of(context).colorScheme.primary),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                label,
                style: TextStyle(
                  fontSize: 13,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ),
            ),
            Text(
              value,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w800,
              ),
            ),
          ],
        ),
      );
  return showDialog<void>(
    context: context,
    builder: (dialogContext) => AppAlertDialog(
      title: Text(UiText.t(dialogContext, 'Ringkasan live')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row(Icons.timer_outlined, UiText.t(dialogContext, 'Durasi'),
              formatLiveDuration(duration)),
          row(Icons.remove_red_eye_outlined,
              UiText.t(dialogContext, 'Penonton puncak'), '$peak'),
          if (!isPersonal) ...[
            row(Icons.shopping_bag_outlined,
                UiText.t(dialogContext, 'Order dari live'), '$orders'),
            row(Icons.payments_outlined, UiText.t(dialogContext, 'Pendapatan'),
                formatMoney(currency, gmv)),
          ],
          row(Icons.favorite_outline, UiText.t(dialogContext, 'Suka'),
              '$likes'),
        ],
      ),
      actions: [
        FilledButton(
          onPressed: () => Navigator.of(dialogContext).pop(),
          child: Text(UiText.t(dialogContext, 'Tutup')),
        ),
      ],
    ),
  );
}

class LivePromotionsSheet extends StatefulWidget {
  const LivePromotionsSheet({
    super.key,
    required this.liveId,
    required this.accountId,
    required this.products,
    required this.flashSales,
    required this.vouchers,
    required this.onLiveUpdated,
  });

  final int liveId;
  final String accountId;
  final List<Map<String, dynamic>> products;
  final List<Map<String, dynamic>> flashSales;
  final List<Map<String, dynamic>> vouchers;
  final ValueChanged<Map<String, dynamic>> onLiveUpdated;

  @override
  State<LivePromotionsSheet> createState() => _LivePromotionsSheetState();
}

class _LivePromotionsSheetState extends State<LivePromotionsSheet> {
  late List<Map<String, dynamic>> _flashSales;
  late List<Map<String, dynamic>> _vouchers;
  bool _busy = false;

  String get _currency {
    if (widget.products.isNotEmpty) {
      return '${widget.products.first['currency'] ?? 'IDR'}';
    }
    return 'IDR';
  }

  @override
  void initState() {
    super.initState();
    _flashSales = widget.flashSales
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
    _vouchers =
        widget.vouchers.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  void _applyLive(Map<String, dynamic> live) {
    setState(() {
      _flashSales = (live['flash_sales'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      _vouchers = (live['vouchers'] as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    });
    widget.onLiveUpdated(live);
  }

  Map<String, dynamic>? _activeFlash(int serviceId) {
    for (final sale in _flashSales) {
      if (sale['service_id'] == serviceId && sale['active'] == true) {
        return sale;
      }
    }
    return null;
  }

  double _effectivePrice(Map<String, dynamic> product) {
    final price = (product['price'] as num?)?.toDouble() ?? 0;
    final discount = (product['discount_price'] as num?)?.toDouble();
    if (discount != null && discount > 0 && discount < price) return discount;
    return price;
  }

  Future<void> _createFlash(Map<String, dynamic> product) async {
    final serviceId = product['service_id'];
    if (serviceId is! int) return;
    final priceCtrl = TextEditingController(
      text: (_effectivePrice(product) * 0.8).round().toString(),
    );
    final stockCtrl = TextEditingController();
    var duration = 10;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Buat flash sale')),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                '${product['name'] ?? ''}',
                style: const TextStyle(fontWeight: FontWeight.w700),
              ),
              const SizedBox(height: 10),
              TextField(
                controller: priceCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Harga flash sale'),
                  prefixText: '$_currency ',
                ),
              ),
              const SizedBox(height: 10),
              DropdownButtonFormField<int>(
                initialValue: duration,
                decoration: InputDecoration(
                  labelText:
                      '${UiText.t(dialogContext, 'Durasi')} (${UiText.t(dialogContext, 'Menit')})',
                ),
                items: const [5, 10, 15, 30, 60]
                    .map((minutes) => DropdownMenuItem<int>(
                          value: minutes,
                          child: Text('$minutes'),
                        ))
                    .toList(),
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => duration = value);
                  }
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: stockCtrl,
                keyboardType: TextInputType.number,
                decoration: InputDecoration(
                  labelText: UiText.t(dialogContext, 'Stok'),
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () {
                final price = num.tryParse(priceCtrl.text.trim());
                if (price == null || price <= 0) return;
                Navigator.of(dialogContext).pop({
                  'service_id': serviceId,
                  'discount_price': price,
                  'duration_minutes': duration,
                  if (stockCtrl.text.trim().isNotEmpty)
                    'stock_limit': int.tryParse(stockCtrl.text.trim()),
                });
              },
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
      ),
    );
    priceCtrl.dispose();
    stockCtrl.dispose();
    if (result == null || !mounted) return;
    await _submitFlash(result);
  }

  Future<void> _submitFlash(Map<String, dynamic> body) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/${widget.liveId}/flash-sale',
            body,
            widget.accountId,
          );
      if (!mounted) return;
      final live = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (live != null) _applyLive(live);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopFlash(int serviceId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.delete(
            'live/${widget.liveId}/flash-sale/$serviceId',
            accountId: widget.accountId,
          );
      if (!mounted) return;
      final live = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (live != null) _applyLive(live);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _createVoucher() async {
    final codeCtrl = TextEditingController();
    final valueCtrl = TextEditingController(text: '10');
    final minCtrl = TextEditingController(text: '0');
    final maxCtrl = TextEditingController();
    final quotaCtrl = TextEditingController();
    var type = 'percent';
    var duration = 30;
    final result = await showDialog<Map<String, dynamic>>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Buat voucher')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SegmentedButton<String>(
                  segments: [
                    ButtonSegment<String>(
                      value: 'percent',
                      label: Text(UiText.t(dialogContext, 'Persen')),
                    ),
                    ButtonSegment<String>(
                      value: 'fixed',
                      label: Text(UiText.t(dialogContext, 'Nominal')),
                    ),
                  ],
                  selected: {type},
                  onSelectionChanged: (selection) =>
                      setDialogState(() => type = selection.first),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: codeCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Kode voucher'),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: valueCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Nilai diskon'),
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: minCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Min. belanja'),
                    prefixText: '$_currency ',
                  ),
                ),
                if (type == 'percent') ...[
                  const SizedBox(height: 8),
                  TextField(
                    controller: maxCtrl,
                    keyboardType: TextInputType.number,
                    decoration: InputDecoration(
                      labelText: UiText.t(dialogContext, 'Maks. diskon'),
                      prefixText: '$_currency ',
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                TextField(
                  controller: quotaCtrl,
                  keyboardType: TextInputType.number,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Kuota'),
                  ),
                ),
                const SizedBox(height: 8),
                DropdownButtonFormField<int>(
                  initialValue: duration,
                  decoration: InputDecoration(
                    labelText:
                        '${UiText.t(dialogContext, 'Durasi')} (${UiText.t(dialogContext, 'Menit')})',
                  ),
                  items: const [15, 30, 60, 120, 240]
                      .map((minutes) => DropdownMenuItem<int>(
                            value: minutes,
                            child: Text('$minutes'),
                          ))
                      .toList(),
                  onChanged: (value) {
                    if (value != null) {
                      setDialogState(() => duration = value);
                    }
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () {
                final value = num.tryParse(valueCtrl.text.trim());
                if (value == null || value <= 0) return;
                Navigator.of(dialogContext).pop({
                  if (codeCtrl.text.trim().isNotEmpty)
                    'code': codeCtrl.text.trim(),
                  'discount_type': type,
                  'discount_value': value,
                  'min_spend': num.tryParse(minCtrl.text.trim()) ?? 0,
                  if (type == 'percent' && maxCtrl.text.trim().isNotEmpty)
                    'max_discount': num.tryParse(maxCtrl.text.trim()),
                  'quota': int.tryParse(quotaCtrl.text.trim()) ?? 0,
                  'duration_minutes': duration,
                });
              },
              child: Text(UiText.t(dialogContext, 'Simpan')),
            ),
          ],
        ),
      ),
    );
    codeCtrl.dispose();
    valueCtrl.dispose();
    minCtrl.dispose();
    maxCtrl.dispose();
    quotaCtrl.dispose();
    if (result == null || !mounted) return;
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/${widget.liveId}/voucher',
            result,
            widget.accountId,
          );
      if (!mounted) return;
      final voucher = data['voucher'] is Map
          ? Map<String, dynamic>.from(data['voucher'] as Map)
          : null;
      if (voucher != null) {
        setState(() {
          _vouchers.removeWhere(
            (item) => item['voucher_id'] == voucher['voucher_id'],
          );
          _vouchers.insert(0, voucher);
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _stopVoucher(int voucherId) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.delete(
            'live/${widget.liveId}/voucher/$voucherId',
            accountId: widget.accountId,
          );
      if (!mounted) return;
      setState(() {
        _vouchers.removeWhere((item) => item['voucher_id'] == voucherId);
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Widget _flashTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (widget.products.isEmpty) {
      return Center(
        child: Text(UiText.t(context, 'Tidak ada produk')),
      );
    }
    return ListView.separated(
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 24),
      itemCount: widget.products.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final product = widget.products[index];
        final serviceId = product['service_id'];
        final active = serviceId is int ? _activeFlash(serviceId) : null;
        final price = _effectivePrice(product);
        final flashPrice = active?['discount_price'] as num?;
        return Padding(
          padding: const EdgeInsets.symmetric(vertical: 8),
          child: Row(
            children: [
              LiveProductThumb(product: product, size: 48),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${product['name'] ?? ''}',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      active != null
                          ? '${formatMoney(_currency, flashPrice)} · ${UiText.t(context, 'Flash sale')}'
                          : formatMoney(_currency, price),
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w800,
                        color: active != null
                            ? context.sekitar.danger
                            : scheme.primary,
                      ),
                    ),
                    if (active != null)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: LayoutBuilder(
                          builder: (context, constraints) => Row(
                            children: [
                              LiveCountdownText(
                                endAt: DateTime.tryParse(
                                  '${active['ends_at'] ?? ''}',
                                )?.toLocal(),
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                              if (active['remaining_stock'] != null) ...[
                                const SizedBox(width: 8),
                                Flexible(
                                  child: Text(
                                    '${UiText.t(context, 'Stok')} ${active['remaining_stock']}',
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (active != null)
                OutlinedButton(
                  onPressed: _busy
                      ? null
                      : () => _stopFlash(active['service_id'] as int),
                  child: Text(UiText.t(context, 'Hentikan')),
                )
              else
                FilledButton.tonal(
                  onPressed: _busy ? null : () => _createFlash(product),
                  child: Text(UiText.t(context, 'Buat flash sale')),
                ),
            ],
          ),
        );
      },
    );
  }

  Widget _voucherTab(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: Align(
            alignment: Alignment.centerRight,
            child: FilledButton.icon(
              onPressed: _busy ? null : _createVoucher,
              icon: const Icon(Icons.add_rounded),
              label: Text(UiText.t(context, 'Buat voucher')),
            ),
          ),
        ),
        Expanded(
          child: _vouchers.isEmpty
              ? Center(
                  child: Icon(
                    Icons.confirmation_number_outlined,
                    size: 48,
                    color: scheme.onSurfaceVariant,
                  ),
                )
              : ListView.separated(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 24),
                  itemCount: _vouchers.length,
                  separatorBuilder: (_, __) => const SizedBox(height: 8),
                  itemBuilder: (context, index) {
                    final voucher = _vouchers[index];
                    final type = '${voucher['discount_type']}';
                    final value = voucher['discount_value'] as num? ?? 0;
                    final valueLabel = type == 'percent'
                        ? '$value%'
                        : formatMoney(_currency, value);
                    final voucherId = voucher['voucher_id'];
                    return Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: scheme.surfaceContainerLow,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: scheme.outlineVariant),
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 44,
                            height: 44,
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: Icon(
                              Icons.confirmation_number_outlined,
                              color: scheme.primary,
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Text(
                                      '${voucher['code'] ?? ''}',
                                      style: const TextStyle(
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w900,
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 2,
                                      ),
                                      decoration: BoxDecoration(
                                        color: scheme.primaryContainer,
                                        borderRadius: BorderRadius.circular(6),
                                      ),
                                      child: Text(
                                        valueLabel,
                                        style: TextStyle(
                                          fontSize: 10.5,
                                          fontWeight: FontWeight.w900,
                                          color: scheme.primary,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 3),
                                Text(
                                  [
                                    if ((voucher['min_spend'] as num? ?? 0) > 0)
                                      '${UiText.t(context, 'Min. belanja')} ${formatMoney(_currency, voucher['min_spend'] as num)}',
                                    if ((voucher['quota'] as num? ?? 0) > 0)
                                      '${UiText.t(context, 'Kuota')} ${voucher['claimed_count']}/${voucher['quota']}',
                                  ].join(' · '),
                                  style: TextStyle(
                                    fontSize: 10.5,
                                    color: scheme.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          OutlinedButton(
                            onPressed: _busy || voucherId is! int
                                ? null
                                : () => _stopVoucher(voucherId),
                            child: Text(UiText.t(context, 'Hentikan')),
                          ),
                        ],
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        height: MediaQuery.sizeOf(context).height * 0.82,
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: DefaultTabController(
          length: 2,
          child: Column(
            children: [
              const SizedBox(height: 8),
              Container(
                width: 38,
                height: 4,
                decoration: BoxDecoration(
                  color: scheme.outlineVariant,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 8, 2),
                child: Row(
                  children: [
                    Icon(Icons.local_offer_outlined, color: scheme.primary),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        UiText.t(context, 'Promo'),
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                        ),
                      ),
                    ),
                    IconButton(
                      tooltip: UiText.t(context, 'Tutup'),
                      onPressed: () => Navigator.of(context).pop(),
                      icon: const Icon(Icons.close),
                    ),
                  ],
                ),
              ),
              TabBar(
                tabs: [
                  Tab(text: UiText.t(context, 'Flash sale')),
                  Tab(text: UiText.t(context, 'Voucher')),
                ],
              ),
              Expanded(
                child: TabBarView(
                  children: [
                    _flashTab(context),
                    _voucherTab(context),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LiveVoucherClaimSheet extends StatefulWidget {
  const LiveVoucherClaimSheet({
    super.key,
    required this.vouchers,
    required this.currency,
    required this.onClaim,
  });

  final List<Map<String, dynamic>> vouchers;
  final String currency;
  final Future<Map<String, dynamic>?> Function(Map<String, dynamic> voucher)
      onClaim;

  @override
  State<LiveVoucherClaimSheet> createState() => _LiveVoucherClaimSheetState();
}

class _LiveVoucherClaimSheetState extends State<LiveVoucherClaimSheet> {
  late List<Map<String, dynamic>> _vouchers;
  int? _claimingId;

  @override
  void initState() {
    super.initState();
    _vouchers =
        widget.vouchers.map((item) => Map<String, dynamic>.from(item)).toList();
  }

  Future<void> _claim(Map<String, dynamic> voucher) async {
    final id = voucher['voucher_id'];
    if (id is! int || _claimingId != null) return;
    setState(() => _claimingId = id);
    try {
      final updated = await widget.onClaim(voucher);
      if (!mounted) return;
      if (updated != null) {
        setState(() {
          final index = _vouchers.indexWhere(
            (item) => item['voucher_id'] == id,
          );
          if (index >= 0) {
            _vouchers[index] = updated;
          }
        });
      }
    } finally {
      if (mounted) setState(() => _claimingId = null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return SafeArea(
      top: false,
      child: Container(
        decoration: BoxDecoration(
          color: scheme.surface,
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const SizedBox(height: 8),
            Container(
              width: 38,
              height: 4,
              decoration: BoxDecoration(
                color: scheme.outlineVariant,
                borderRadius: BorderRadius.circular(2),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 8, 4),
              child: Row(
                children: [
                  Icon(Icons.confirmation_number_outlined,
                      color: scheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      UiText.t(context, 'Voucher'),
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: UiText.t(context, 'Tutup'),
                    onPressed: () => Navigator.of(context).pop(),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
            ),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                padding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
                itemCount: _vouchers.length,
                separatorBuilder: (_, __) => const SizedBox(height: 8),
                itemBuilder: (context, index) {
                  final voucher = _vouchers[index];
                  final type = '${voucher['discount_type']}';
                  final value = voucher['discount_value'] as num? ?? 0;
                  final valueLabel = type == 'percent'
                      ? '$value%'
                      : formatMoney(widget.currency, value);
                  final claimed = voucher['claimed'] == true;
                  final active = voucher['active'] == true;
                  final minSpend = voucher['min_spend'] as num? ?? 0;
                  final voucherId = voucher['voucher_id'];
                  final busy = _claimingId == voucherId;
                  return Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: scheme.outlineVariant),
                    ),
                    child: Row(
                      children: [
                        Container(
                          width: 48,
                          height: 48,
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          alignment: Alignment.center,
                          child: Text(
                            valueLabel,
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w900,
                              color: scheme.primary,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                '${voucher['code'] ?? ''}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w900,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                [
                                  if (minSpend > 0)
                                    '${UiText.t(context, 'Min. belanja')} ${formatMoney(widget.currency, minSpend)}',
                                  if (voucher['ends_at'] != null)
                                    _formatEnd(
                                      context,
                                      '${voucher['ends_at']}',
                                    ),
                                ].join(' · '),
                                style: TextStyle(
                                  fontSize: 10.5,
                                  color: scheme.onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 8),
                        if (claimed) ...[
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: scheme.primaryContainer,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Text(
                              UiText.t(context, 'Diklaim'),
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w800,
                                color: scheme.primary,
                              ),
                            ),
                          ),
                          IconButton(
                            tooltip: UiText.t(context, 'Salin'),
                            onPressed: () async {
                              await Clipboard.setData(
                                ClipboardData(
                                  text: '${voucher['code'] ?? ''}',
                                ),
                              );
                              if (!context.mounted) return;
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(UiText.t(
                                      context, 'Kode voucher disalin.')),
                                ),
                              );
                            },
                            icon: const Icon(Icons.copy_rounded, size: 18),
                          ),
                        ] else
                          FilledButton(
                            onPressed:
                                active && !busy ? () => _claim(voucher) : null,
                            style: FilledButton.styleFrom(
                              minimumSize: const Size(0, 36),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                            ),
                            child: busy
                                ? const SizedBox(
                                    width: 16,
                                    height: 16,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2,
                                    ),
                                  )
                                : Text(UiText.t(context, 'Klaim')),
                          ),
                      ],
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  String _formatEnd(BuildContext context, String raw) {
    final dt = DateTime.tryParse(raw)?.toLocal();
    if (dt == null) return '';
    final loc = MaterialLocalizations.of(context);
    final time = loc.formatTimeOfDay(
      TimeOfDay.fromDateTime(dt),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '${loc.formatMediumDate(dt)} $time';
  }
}

extension _LiveOrientationTurns on NativeDeviceOrientation {
  bool get liveIsLandscape =>
      this == NativeDeviceOrientation.landscapeLeft ||
      this == NativeDeviceOrientation.landscapeRight;

  int get liveQuarterTurns => switch (this) {
        NativeDeviceOrientation.landscapeRight => 1,
        NativeDeviceOrientation.portraitDown => 2,
        NativeDeviceOrientation.landscapeLeft => 3,
        _ => 0,
      };
}

extension _LiveOrientedSize on Size {
  Size orientatedForLive(NativeDeviceOrientation orientation) {
    return orientation.liveIsLandscape
        ? Size(width, height)
        : Size(height, width);
  }
}

/// Camera preview wrapper that does not call `stopPreview()` when it is
/// disposed. The plugin preview stops the stream when removed from the tree,
/// which would kill a live session when the host minimises the screen.
class LiveCameraPreview extends StatefulWidget {
  const LiveCameraPreview({
    super.key,
    required this.controller,
    this.fit = BoxFit.contain,
  });

  final ApiVideoLiveStreamController controller;
  final BoxFit fit;

  @override
  State<LiveCameraPreview> createState() => _LiveCameraPreviewState();
}

class _LiveCameraPreviewState extends State<LiveCameraPreview> {
  late final ApiVideoLiveStreamEventsListener _eventsListener;
  Size _size = const Size(1280, 720);

  @override
  void initState() {
    super.initState();
    _eventsListener = ApiVideoLiveStreamEventsListener(
      onVideoSizeChanged: (size) {
        if (!mounted) return;
        if (size.width > 0 &&
            size.height > 0 &&
            (size.width != _size.width || size.height != _size.height)) {
          setState(() => _size = size);
        }
      },
    );
    widget.controller.addEventsListener(_eventsListener);
    if (widget.controller.isInitialized) {
      widget.controller.videoSize.then((size) {
        if (!mounted || size == null) return;
        if (size.width > 0 &&
            size.height > 0 &&
            (size.width != _size.width || size.height != _size.height)) {
          setState(() => _size = size);
        }
      });
    }
  }

  @override
  void dispose() {
    widget.controller.removeEventsListener(_eventsListener);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    // ignore: invalid_use_of_internal_member
    final textureId = widget.controller.textureId;
    if (textureId == ApiVideoLiveStreamController.kUninitializedTextureId) {
      return const SizedBox.shrink();
    }
    return NativeDeviceOrientationReader(
      builder: (context) {
        final orientation = NativeDeviceOrientationReader.orientation(context);
        final orientedSize = _size.orientatedForLive(orientation);
        return LayoutBuilder(
          builder: (context, constraints) {
            return SizedBox(
              width: constraints.maxWidth,
              height: constraints.maxHeight,
              child: FittedBox(
                fit: widget.fit,
                clipBehavior: Clip.hardEdge,
                child: Center(
                  child: SizedBox(
                    width: orientedSize.width,
                    height: orientedSize.height,
                    child: orientation == NativeDeviceOrientation.portraitUp
                        ? Texture(textureId: textureId)
                        : RotatedBox(
                            quarterTurns: orientation.liveQuarterTurns,
                            child: Texture(textureId: textureId),
                          ),
                  ),
                ),
              ),
            );
          },
        );
      },
    );
  }
}
