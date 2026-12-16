import 'dart:async';
import 'dart:ui' show ImageFilter;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_network_image.dart';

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

class LiveBadge extends StatelessWidget {
  const LiveBadge({super.key, this.compact = false});

  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: EdgeInsets.symmetric(
        horizontal: compact ? 5 : 7,
        vertical: compact ? 1.5 : 2.5,
      ),
      decoration: BoxDecoration(
        color: const Color(0xFFE11D48),
        borderRadius: BorderRadius.circular(6),
      ),
      child: Text(
        'LIVE',
        style: TextStyle(
          color: Colors.white,
          fontSize: compact ? 8.5 : 9.5,
          fontWeight: FontWeight.w900,
          letterSpacing: 0.6,
        ),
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
  });

  final Map<String, dynamic> product;
  final String label;
  final VoidCallback? onTap;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final price =
        (product['discount_price'] as num?) ?? (product['price'] as num? ?? 0);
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
                        fontSize: 9.5,
                        fontWeight: FontWeight.w800,
                        color: scheme.primary,
                      ),
                    ),
                    Text(
                      '${product['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 12.8,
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
                              fontSize: 11.5,
                              fontWeight: FontWeight.w900,
                              color: scheme.primary,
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
                              fontSize: 10,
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
          style: const TextStyle(color: Colors.white54, fontSize: 11.5),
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
            iconColor: const Color(0xFF22C55E),
            child: Text(
              '${UiText.t(context, '{0} baru saja order', [name])} · $total',
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          );
        }
        if (type == 'join') {
          return _LiveFeedRow(
            icon: Icons.person_add_alt_1,
            iconColor: const Color(0xFF60A5FA),
            child: Text(
              UiText.t(context, '{0} penonton bergabung', ['${entry['data']}']),
              style: const TextStyle(
                color: Colors.white,
                fontSize: 11.5,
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
          padding: const EdgeInsets.fromLTRB(9, 5, 9, 6),
          decoration: BoxDecoration(
            color: Colors.black.withValues(alpha: 0.48),
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
          ),
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$name  ',
                  style: const TextStyle(
                    color: Colors.white,
                    fontWeight: FontWeight.w800,
                    fontSize: 11.5,
                  ),
                ),
                TextSpan(
                  text: body,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11.5,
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
              LiveAvatar(host: sender, radius: 11),
              const SizedBox(width: 6),
              Expanded(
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
          Expanded(
            child: Container(
              padding: const EdgeInsets.fromLTRB(9, 5, 9, 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.48),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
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
    builder: (dialogContext) => AlertDialog(
      title: Text(UiText.t(dialogContext, 'Ringkasan live')),
      content: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          row(Icons.timer_outlined, UiText.t(dialogContext, 'Durasi'),
              formatLiveDuration(duration)),
          row(Icons.remove_red_eye_outlined,
              UiText.t(dialogContext, 'Penonton puncak'), '$peak'),
          row(Icons.shopping_bag_outlined,
              UiText.t(dialogContext, 'Order dari live'), '$orders'),
          row(Icons.payments_outlined, UiText.t(dialogContext, 'Pendapatan'),
              formatMoney(currency, gmv)),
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
