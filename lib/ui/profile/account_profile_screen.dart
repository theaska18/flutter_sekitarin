import 'dart:async';
import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../chat/chat_room_screen.dart';
import '../orders/create_order_screen.dart';
import '../business/chat_order_screen.dart';
import '../common.dart';
import '../widgets/report_account_dialog.dart';
import '../feed/post_detail_screen.dart';
import '../../services/live_status.dart';
import '../live/live_viewer_screen.dart';
import '../live/live_widgets.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/expandable_bio.dart';
import '../widgets/follow_button.dart';
import '../widgets/profile_stats.dart';

import 'follow_list_screen.dart';
import '../theme.dart';
import '../widgets/type_glyph.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Read-only profile for another account. Mirrors the post grid on the
/// owner's Profile tab and is used from posts and comments.
class AccountProfileScreen extends StatefulWidget {
  const AccountProfileScreen({
    super.key,
    required this.accountId,
    this.initialName,
  });

  final int accountId;
  final String? initialName;

  @override
  State<AccountProfileScreen> createState() => _AccountProfileScreenState();
}

class _AccountProfileScreenState extends State<AccountProfileScreen>
    with WidgetsBindingObserver {
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _posts = [];
  int? _postsTotal;
  Map<String, dynamic>? _live;
  Map<String, dynamic>? _reviewSummary;
  List<Map<String, dynamic>> _reviews = [];
  List<Map<String, dynamic>> _services = [];
  bool _loading = true;
  String? _error;
  bool _chatBusy = false;
  bool _orderBusy = false;
  Timer? _presenceTimer;
  StreamSubscription? _presenceSub;
  bool _presenceBusy = false;
  bool _presenceStarted = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_presenceStarted) return;
    _presenceStarted = true;
    final auth = context.read<AuthStore>();
    _presenceSub = auth.ws.events.listen((event) {
      final name = '${event['event']}';
      if (name == 'reconnected' || name.startsWith('presence')) {
        _refreshPresence();
      }
    });
    _startPresenceTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _startPresenceTimer();
      _refreshPresence();
    } else if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.hidden ||
        state == AppLifecycleState.detached) {
      _presenceTimer?.cancel();
      _presenceTimer = null;
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _presenceTimer?.cancel();
    _presenceSub?.cancel();
    super.dispose();
  }

  void _startPresenceTimer() {
    _presenceTimer?.cancel();
    _presenceTimer = Timer.periodic(
      const Duration(seconds: 12),
      (_) => _refreshPresence(),
    );
  }

  Future<void> _refreshPresence() async {
    if (_presenceBusy || !mounted) return;
    final route = ModalRoute.of(context);
    if (route != null && !route.isCurrent) return;
    _presenceBusy = true;
    final api = context.read<AuthStore>().api;
    try {
      final data = await api.get('accounts/${widget.accountId}');
      if (!mounted || data is! Map) return;
      final fresh = data['account'];
      final current = _account;
      if (fresh is! Map || current == null) return;
      setState(() {
        final next = Map<String, dynamic>.from(current);
        for (final key in [
          'is_online',
          'is_active',
          'active_until',
          'allows_presence',
          'order_busy',
        ]) {
          if (fresh.containsKey(key)) next[key] = fresh[key];
        }
        _account = next;
      });
    } catch (_) {
      // Presence refresh is best-effort; keep the last known state.
    } finally {
      _presenceBusy = false;
    }
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final results = await Future.wait([
        api.get('accounts/${widget.accountId}'),
        api.get('accounts/${widget.accountId}/posts', query: {'limit': '50'}),
        fetchActiveLiveForAccount(api, widget.accountId),
        api
            .get('accounts/${widget.accountId}/reviews')
            .then<dynamic>((value) => value)
            .catchError((_) => null),
        api
            .get('accounts/${widget.accountId}/services')
            .then<dynamic>((value) => value)
            .catchError((_) => null),
      ]);
      if (!mounted) return;
      final account = results[0] is Map ? results[0]['account'] : null;
      final posts = results[1] is Map ? results[1]['data'] : null;
      final total = results[1] is Map ? results[1]['total'] : null;
      final live = results[2];
      final reviewData = results[3];
      final serviceData = results[4];
      final parsedPosts = posts is List
          ? posts
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _error = null;
        _account = account is Map ? Map<String, dynamic>.from(account) : null;
        _posts = parsedPosts;
        _postsTotal = total is num ? total.toInt() : parsedPosts.length;
        _live = live is Map ? Map<String, dynamic>.from(live) : null;
        _reviewSummary =
            reviewData is Map && reviewData['summary'] is Map
                ? Map<String, dynamic>.from(reviewData['summary'] as Map)
                : null;
        _reviews = reviewData is Map && reviewData['data'] is List
            ? (reviewData['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
            : <Map<String, dynamic>>[];
        _services = serviceData is Map && serviceData['data'] is List
            ? (serviceData['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
            : <Map<String, dynamic>>[];
      });
    } catch (error) {
      if (mounted) setState(() => _error = apiErrorMessage(context, error));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _retry() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load();
  }

  String _displayName(BuildContext context, Map<String, dynamic>? account) {
    final name = accountName(account);
    return name == 'Akun'
        ? (widget.initialName ?? UiText.t(context, 'Profil'))
        : name;
  }

  int _columnsFor(double width) {
    if (width >= 760) return 5;
    if (width >= 430) return 4;
    if (width >= 300) return 3;
    return 2;
  }

  Future<void> _openLive() async {
    final live = _live;
    if (live == null || live['live_id'] is! int) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) =>
            LiveViewerScreen(liveId: live['live_id'] as int, initialLive: live),
      ),
    );
    if (mounted) await _load();
  }

  Future<void> _chat() async {
    if (_chatBusy) return;
    setState(() => _chatBusy = true);
    try {
      final data = await context.read<AuthStore>().api.post('conversations', {
        'type': 'direct',
        'account_id': widget.accountId,
      });
      final conversation = data['conversation'];
      if (!mounted || conversation is! Map) return;
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ChatRoomScreen(
            conversation: Map<String, dynamic>.from(conversation),
          ),
        ),
      );
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _chatBusy = false);
    }
  }

  bool _isDriverType(String? type) =>
      type != null &&
      (type.startsWith('driver_') || type == 'courier' || type == 'kurir_makanan');

  bool _canOrder(String? type) {
    if (type == null || type == 'personal') return false;
    if (_isDriverType(type)) return true;
    final orderKind = orderTypeForAccount(type) == 'food' ? 'product' : null;
    if (orderKind == null) return _services.isNotEmpty;
    return _services.any((service) => service['kind'] == orderKind);
  }

  String _orderLabel(BuildContext context, String? type) {
    if (_isDriverType(type)) return UiText.t(context, 'Order');
    return orderTypeForAccount(type) == 'food'
        ? UiText.t(context, 'Pesan makanan')
        : UiText.t(context, 'Pesan jasa');
  }

  Future<void> _order() async {
    final account = _account;
    if (account == null || _orderBusy) return;
    final type = account['type_code'] as String?;
    if (!_canOrder(type)) return;
    setState(() => _orderBusy = true);
    try {
      if (_isDriverType(type)) {
        final auth = context.read<AuthStore>();
        final data = await auth.api.post('conversations', {
          'type': 'direct',
          'account_id': widget.accountId,
          if (auth.personalAccountId != null)
            'my_account_id': auth.personalAccountId,
        });
        final raw = data['conversation'];
        if (!mounted || raw is! Map) return;
        final conversation = Map<String, dynamic>.from(raw);
        final id = conversation['conversation_id'] ?? conversation['id'];
        if (id is! int) return;
        await Navigator.of(context).push(
          FluentPageRoute<void>(
            builder: (_) => ChatOrderScreen(
              conversationId: id,
              driverAccountId: widget.accountId,
              driverName: '${account['display_name'] ?? ''}',
            ),
          ),
        );
      } else {
        await Navigator.of(context).push<bool>(
          FluentPageRoute(
            builder: (_) =>
                CreateOrderScreen(account: account, services: _services),
          ),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _orderBusy = false);
    }
  }

  Widget _orderButton(BuildContext context, Map<String, dynamic>? account) {
    final type = account?['type_code'] as String?;
    if (type == null || type == 'personal') return const SizedBox.shrink();
    final enabled = _canOrder(type);
    final isDriver = _isDriverType(type);
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_orderBusy)
          const SizedBox(
            width: 15,
            height: 15,
            child: ProgressRing(strokeWidth: 1.8),
          )
        else
          Icon(
            isDriver ? FluentIcons.taxi : FluentIcons.shopping_cart,
            size: 15,
          ),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            _orderLabel(context, type),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
      ],
    );
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    );
    return SizedBox(
      height: 36,
      child: FilledButton(
        onPressed: enabled && !_orderBusy ? _order : null,
        style: style,
        child: label,
      ),
    );
  }

  Future<void> _copyHandle(Map<String, dynamic>? account) async {
    final handle = '${account?['handle'] ?? ''}'.trim();
    if (handle.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: '@$handle'));
    if (!mounted) return;
    showAppToast(context, UiText.t(context, 'Username disalin.'));
  }

  void _applyFollowResult(Map<String, dynamic> data) {
    if (!mounted) return;
    final current = _account;
    if (current == null) return;
    setState(() {
      final next = Map<String, dynamic>.from(current);
      next['is_following'] = data['is_following'] == true;
      if (data['followers_count'] is num) {
        next['followers_count'] = (data['followers_count'] as num).toInt();
      }
      if (data['following_count'] is num) {
        next['following_count'] = (data['following_count'] as num).toInt();
      }
      _account = next;
    });
  }

  void _openFollowList(int initialTab) {
    final account = _account;
    Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => FollowListScreen(
          accountId: widget.accountId,
          initialTab: initialTab,
          accountName: _displayName(context, account),
          followersCount:
              (account?['followers_count'] as num?)?.toInt() ?? 0,
          followingCount:
              (account?['following_count'] as num?)?.toInt() ?? 0,
        ),
      ),
    );
  }

  Future<void> _openPost(Map<String, dynamic> post) async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) =>
            PostDetailScreen(postId: post['post_id'] as int, initial: post),
      ),
    );
  }

  Widget _bar(BuildContext context, double width, double height) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: FluentTheme.of(context).resources.controlFillColorSecondary,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  Widget _profileSkeleton(BuildContext context) {
    Widget statSkeleton() => Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        _bar(context, 22, 15),
        const SizedBox(height: 5),
        _bar(context, 54, 10),
      ],
    );
    return Card(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: BoxDecoration(
                    color: FluentTheme.of(
                      context,
                    ).resources.controlFillColorSecondary,
                    shape: BoxShape.circle,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Row(
                    children: [
                      Expanded(child: statSkeleton()),
                      Expanded(child: statSkeleton()),
                      Expanded(child: statSkeleton()),
                    ],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            _bar(context, 150, 16),
            const SizedBox(height: 6),
            _bar(context, 84, 12),
            const SizedBox(height: 12),
            Row(
              children: [
                Expanded(
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: FluentTheme.of(
                        context,
                      ).resources.controlFillColorSecondary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Container(
                    height: 44,
                    decoration: BoxDecoration(
                      color: FluentTheme.of(
                        context,
                      ).resources.controlFillColorSecondary,
                      borderRadius: BorderRadius.circular(8),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _postsSkeleton(BuildContext context, int columns) {
    return GridView.builder(
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: columns * 2,
      itemBuilder: (_, __) => Container(
        decoration: BoxDecoration(
          color: FluentTheme.of(context).resources.controlFillColorSecondary,
          borderRadius: BorderRadius.circular(8),
        ),
      ),
    );
  }

  Widget _profileError(BuildContext context, String message) {
    final scheme = _schemeOf(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 420),
        child: Card(
          margin: EdgeInsets.zero,
          padding: EdgeInsets.zero,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  FluentIcons.cloud_not_synced,
                  size: 36,
                  color: scheme.onSurfaceVariant,
                ),
                const SizedBox(height: 10),
                Text(
                  message,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 14),
                FilledButton(
                  onPressed: _retry,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.refresh, size: 16),
                      const SizedBox(width: 6),
                      Text(UiText.t(context, 'Coba lagi')),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _emptyPosts(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 34),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 50,
            height: 50,
            decoration: BoxDecoration(
              color: accent.withValues(alpha: 0.11),
              borderRadius: BorderRadius.circular(13),
            ),
            child: Icon(FluentIcons.picture_library, size: 24, color: accent),
          ),
          const SizedBox(height: 10),
          Text(
            UiText.t(context, 'Belum ada post'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: FontWeight.w600,
              color: theme.resources.textFillColorPrimary,
            ),
          ),
          const SizedBox(height: 3),
          Text(
            UiText.t(context, 'Pengguna ini belum membagikan post.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              color: theme.resources.textFillColorSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _messageButton(BuildContext context, {required bool primary}) {
    final label = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (_chatBusy)
          const SizedBox(
            width: 15,
            height: 15,
            child: ProgressRing(strokeWidth: 1.8),
          )
        else
          const Icon(FluentIcons.chat, size: 15),
        const SizedBox(width: 5),
        Flexible(
          child: Text(
            UiText.t(context, 'Kirim pesan'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12.5),
          ),
        ),
      ],
    );
    final style = ButtonStyle(
      padding: const WidgetStatePropertyAll(
        EdgeInsets.symmetric(horizontal: 12),
      ),
      shape: WidgetStatePropertyAll(
        RoundedRectangleBorder(borderRadius: BorderRadius.circular(7)),
      ),
    );
    return SizedBox(
      height: 36,
      child: primary
          ? FilledButton(
              onPressed: _chatBusy ? null : _chat,
              style: style,
              child: label,
            )
          : Button(
              onPressed: _chatBusy ? null : _chat,
              style: style,
              child: label,
            ),
    );
  }

  Widget _starsRow(double average, {double size = 13}) {
    final color = context.sekitar.warningBright;
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 1; i <= 5; i++)
          Icon(
            i <= average.round()
                ? FluentIcons.favorite_star_fill
                : FluentIcons.favorite_star,
            size: size,
            color: color,
          ),
      ],
    );
  }

  Future<void> _showReviewsSheet(BuildContext context) async {
    final media = MediaQuery.sizeOf(context);
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetContext) {
        final theme = FluentTheme.of(sheetContext);
        final muted = theme.resources.textFillColorSecondary;
        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(maxHeight: media.height * 0.7),
            child: Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const Icon(FluentIcons.favorite_star, size: 16),
                      const SizedBox(width: 6),
                      Text(
                        UiText.t(sheetContext, 'Rating'),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  if (_reviews.isEmpty)
                    Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Text(
                        UiText.t(sheetContext, 'Belum ada ulasan'),
                        style: TextStyle(fontSize: 12.5, color: muted),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: EdgeInsets.zero,
                        itemCount: _reviews.length,
                        separatorBuilder: (_, __) => Divider(
                          size: 1,
                          style: DividerThemeData(
                            thickness: 0.5,
                            decoration: BoxDecoration(
                              color: theme.resources.dividerStrokeColorDefault,
                            ),
                          ),
                        ),
                        itemBuilder: (context, index) {
                          final review = _reviews[index];
                          final rating =
                              (review['rating'] as num? ?? 0).toDouble();
                          final body = '${review['body'] ?? ''}'.trim();
                          final when = review['created_at'] != null
                              ? timeAgoShort(review['created_at'])
                              : '';
                          return Padding(
                            padding: const EdgeInsets.symmetric(vertical: 6),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: Text(
                                        '${review['display_name'] ?? ''}',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          fontSize: 12.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                    ),
                                    if (when.isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(
                                          right: 6,
                                        ),
                                        child: Text(
                                          when,
                                          style: TextStyle(
                                            fontSize: 10.5,
                                            color: muted,
                                          ),
                                        ),
                                      ),
                                    _starsRow(rating, size: 12),
                                  ],
                                ),
                                if (body.isNotEmpty) ...[
                                  const SizedBox(height: 2),
                                  Text(
                                    body,
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      height: 1.3,
                                      color: muted,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _ratingRow(BuildContext context, String type) {
    if (type.isEmpty || type == 'personal') return const SizedBox.shrink();
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final count = (_reviewSummary?['count'] as num? ?? 0).toInt();
    final average = (_reviewSummary?['average'] as num? ?? 0).toDouble();
    if (count <= 0) {
      return Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text(
          UiText.t(context, 'Belum ada rating'),
          style: TextStyle(fontSize: 11.5, color: muted),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Semantics(
        button: true,
        label:
            '${UiText.t(context, 'Rating')} ${average.toStringAsFixed(1)} ($count) · ${UiText.t(context, 'Lihat ulasan')}',
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: () => _showReviewsSheet(context),
          child: Row(
            children: [
              _starsRow(average, size: 14),
              const SizedBox(width: 5),
              Text(
                average.toStringAsFixed(1),
                style: const TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 3),
              Text(
                '($count)',
                style: TextStyle(fontSize: 11.5, color: muted),
              ),
              const Spacer(),
              Text(
                UiText.t(context, 'Lihat ulasan'),
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: _schemeOf(context).primary,
                ),
              ),
              Icon(
                FluentIcons.chevron_right,
                size: 14,
                color: _schemeOf(context).primary,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _businessInfo(
    BuildContext context,
    Map<String, dynamic>? account,
    String type,
  ) {
    if (type == 'personal' || type.isEmpty) return const SizedBox.shrink();
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    final accountAddress = '${account?['address'] ?? ''}'.trim();
    final location = account?['location'];
    final locationAddress = location is Map
        ? '${location['address'] ?? ''}'.trim()
        : '';
    final address = accountAddress.isNotEmpty
        ? accountAddress
        : locationAddress;
    final hoursRaw = account?['hours'];
    final hours = hoursRaw is List
        ? hoursRaw.whereType<Map>().toList()
        : const <Map>[];
    Map? today;
    if (hours.isNotEmpty) {
      final weekday = DateTime.now().weekday % 7;
      for (final hour in hours) {
        if ((hour['weekday'] as num?)?.toInt() == weekday) {
          today = hour;
          break;
        }
      }
    }
    if (address.isEmpty && today == null) return const SizedBox.shrink();
    const weekdayKeys = ['Min', 'Sen', 'Sel', 'Rab', 'Kam', 'Jum', 'Sab'];
    final weekdayLabel = UiText.t(
      context,
      weekdayKeys[(DateTime.now().weekday % 7).clamp(0, 6)],
    );
    final closed = today?['is_closed'] == true || today == null;
    final hoursText = closed
        ? '${UiText.t(context, 'Jam buka')}: '
              '${weekdayLabel} · ${UiText.t(context, 'Tutup')}'
        : '${UiText.t(context, 'Jam buka')}: '
              '$weekdayLabel ${today['open_time']}-${today['close_time']}';
    return Padding(
      padding: const EdgeInsets.only(top: 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (address.isNotEmpty)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 1),
                  child: Icon(FluentIcons.map_pin, size: 14, color: secondary),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    address,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.3,
                      color: secondary,
                    ),
                  ),
                ),
              ],
            ),
          if (address.isNotEmpty && today != null) const SizedBox(height: 4),
          if (today != null)
            Row(
              children: [
                Icon(FluentIcons.clock, size: 14, color: secondary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    hoursText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 11.5, color: secondary),
                  ),
                ),
              ],
            ),
        ],
      ),
    );
  }

  Widget _profileCard(BuildContext context) {
    final account = _account;
    final token = context.read<AuthStore>().api.accessToken;
    final type = account?['type_code'] as String? ?? '';
    final showType = type.isNotEmpty && type != 'personal';
    final name = _displayName(context, account);
    final typeLabel = businessTypeName(
      context,
      type,
      '${account?['type_label'] ?? ''}',
    );
    final handle = '${account?['handle'] ?? ''}'.trim();
    final following = account?['is_following'] == true;
    final isSelf = account?['is_self'] == true;
    final accent = FluentTheme.of(context).accentColor.normal;
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    final typeColorValue = typeColor(context, type);

    final isBusiness = showType;
    final activeNow = account != null &&
        (isBusiness
            ? account['is_active'] == true
            : account['is_online'] == true);
    final presenceLabel = activeNow
        ? UiText.t(context, 'Aktif sekarang')
        : UiText.t(context, 'Tidak aktif');
    final baseAvatar = AccountAvatar(
      account: account,
      radius: 28,
      token: token,
      fallbackIcon: typeIcon(type),
      fallbackType: type,
      backgroundColor: typeColorValue.withValues(alpha: 0.15),
      foregroundColor: typeColorValue,
    );
    final statusAvatar = account == null
        ? baseAvatar
        : Semantics(
            label: '$name, $presenceLabel',
            child: ExcludeSemantics(
              child: Stack(
                clipBehavior: Clip.none,
                children: [
                  baseAvatar,
                  PositionedDirectional(
                    top: 1,
                    end: 1,
                    child: Tooltip(
                      message: presenceLabel,
                      child: Container(
                        width: 14,
                        height: 14,
                        decoration: BoxDecoration(
                          color: activeNow
                              ? context.sekitar.success
                              : context.sekitar.muted,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme
                                .resources
                                .cardBackgroundFillColorDefault,
                            width: 2.2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.16),
                              blurRadius: 2,
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
          );
    final avatar = _live != null
        ? LiveProfileRing(
            onTap: _openLive,
            label: UiText.t(context, 'Sedang live'),
            size: 66,
            child: statusAvatar,
          )
        : statusAvatar;

    return Card(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              crossAxisAlignment: CrossAxisAlignment.center,
              children: [
                avatar,
                const SizedBox(width: 12),
                Expanded(
                  child: ProfileStats(
                    posts: _postsTotal ?? _posts.length,
                    followers:
                        (account?['followers_count'] as num?)?.toInt() ?? 0,
                    following:
                        (account?['following_count'] as num?)?.toInt() ?? 0,
                    onFollowersTap: () => _openFollowList(0),
                    onFollowingTap: () => _openFollowList(1),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Semantics(
              container: true,
              child: Row(
                children: [
                  Flexible(
                    child: Text(
                      name,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                  ),
                  if (account?['verified'] == true) ...[
                    const SizedBox(width: 4),
                    Semantics(
                      label: UiText.t(context, 'Terverifikasi'),
                      child: Icon(
                        FluentIcons.verified_brand,
                        size: 15,
                        color: context.sekitar.success,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 1),
            Row(
              children: [
                Flexible(
                  child: Semantics(
                    container: true,
                    child: Text(
                      '@$handle',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 12.5, color: secondary),
                    ),
                  ),
                ),
                if (showType) ...[
                  const SizedBox(width: 6),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: typeColorValue.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        TypeGlyph(
                          type: type,
                          size: 11,
                          color: typeColorValue,
                        ),
                        const SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            typeLabel,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 10.5,
                              fontWeight: FontWeight.w600,
                              color: typeColorValue,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
                if (handle.isNotEmpty) ...[
                  const SizedBox(width: 2),
                  Tooltip(
                    message: UiText.t(context, 'Salin username'),
                    child: SizedBox(
                      width: 26,
                      height: 26,
                      child: IconButton(
                        iconButtonMode: IconButtonMode.small,
                        onPressed: () => _copyHandle(account),
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                        ),
                        icon: Icon(
                          FluentIcons.copy,
                          size: 14,
                          color: secondary,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
            if (_live != null) ...[
              const SizedBox(height: 6),
              Semantics(
                button: true,
                label: UiText.t(context, 'Sedang live'),
                child: ExcludeSemantics(
                  child: HoverButton(
                    onPressed: _openLive,
                    builder: (context, states) {
                      final pressed = states.isPressed;
                      return Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: accent.withValues(
                            alpha: pressed ? 0.22 : 0.12,
                          ),
                          borderRadius: BorderRadius.circular(7),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Container(
                              width: 6,
                              height: 6,
                              decoration: BoxDecoration(
                                color: accent,
                                shape: BoxShape.circle,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              UiText.t(context, 'Sedang live'),
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                            const SizedBox(width: 2),
                            Icon(
                              FluentIcons.chevron_right,
                              size: 11,
                              color: accent,
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ),
            ],
            if ('${account?['bio'] ?? ''}'.trim().isNotEmpty) ...[
              const SizedBox(height: 6),
              Semantics(
                container: true,
                child: ExpandableBio('${account?['bio']}'),
              ),
            ],
            _businessInfo(context, account, type),
            _ratingRow(context, type),
            const SizedBox(height: 8),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _messageButton(
                  context,
                  primary: following || isSelf,
                ),
                _orderButton(context, account),
                if (account != null && !isSelf)
                  FollowButton(
                    accountId: widget.accountId,
                    initialFollowing: following,
                    onChanged: _applyFollowResult,
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _postTile(BuildContext context, Map<String, dynamic> post) {
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    final media = post['media'];
    final first = media is List && media.isNotEmpty ? media.first : null;
    final caption = '${post['caption'] ?? ''}'.trim();
    final token = context.read<AuthStore>().api.accessToken;
    final headers = token == null || token.isEmpty
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    final fallbackColor = theme.resources.controlFillColorSecondary;
    return Semantics(
      button: true,
      label: caption.isEmpty
          ? UiText.t(context, 'Post')
          : '${UiText.t(context, 'Post')}: $caption',
      child: ExcludeSemantics(
        child: HoverButton(
          onPressed: () => _openPost(post),
          builder: (context, states) {
            final pressed = states.isPressed;
            return AnimatedOpacity(
              duration: const Duration(milliseconds: 100),
              opacity: pressed ? 0.82 : 1,
              child: ClipRRect(
                borderRadius: BorderRadius.circular(8),
                child: first is Map
                    ? AppNetworkImage(
                        url: AppConfig.absoluteUrl('${first['url'] ?? ''}'),
                        headers: headers,
                        fit: BoxFit.cover,
                        lowQuality: true,
                        thumbnailWidth: 240,
                        errorWidget: ColoredBox(
                          color: fallbackColor,
                          child: Center(
                            child: Icon(
                              FluentIcons.photo_error,
                              size: 22,
                              color: secondary,
                            ),
                          ),
                        ),
                      )
                    : Container(
                        color: fallbackColor,
                        padding: const EdgeInsets.all(8),
                        alignment: caption.isEmpty
                            ? Alignment.center
                            : Alignment.centerLeft,
                        child: caption.isEmpty
                            ? Icon(
                                FluentIcons.document,
                                size: 22,
                                color: secondary,
                              )
                            : Text(
                                caption,
                                maxLines: 4,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 11.5,
                                  height: 1.25,
                                ),
                              ),
                      ),
              ),
            );
          },
        ),
      ),
    );
  }

  Widget _postsPane(BuildContext context, int columns, {required bool scrollable}) {
    if (_loading) {
      return scrollable
          ? const Center(child: ProgressRing())
          : const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: ProgressRing()),
            );
    }
    if (_error != null) {
      final error = _profileError(context, _error!);
      return scrollable
          ? Center(child: SingleChildScrollView(child: error))
          : Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: error,
            );
    }
    if (_posts.isEmpty) {
      final empty = _emptyPosts(context);
      return scrollable
          ? Center(child: SingleChildScrollView(child: empty))
          : empty;
    }
    return GridView.builder(
      shrinkWrap: !scrollable,
      physics: scrollable
          ? const ClampingScrollPhysics()
          : const NeverScrollableScrollPhysics(),
      padding: EdgeInsets.zero,
      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: columns,
        crossAxisSpacing: 6,
        mainAxisSpacing: 6,
      ),
      itemCount: _posts.length,
      itemBuilder: (context, index) => _postTile(context, _posts[index]),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    final name = _displayName(context, account);
    return AppScaffold(
      backgroundColor: sekitarSolidSurface(context),
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(name, maxLines: 1, overflow: TextOverflow.ellipsis),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Laporkan akun'),
            child: IconButton(
              iconButtonMode: IconButtonMode.small,
              icon: const Icon(FluentIcons.flag),
              onPressed: () => showReportAccountDialog(
                context,
                accountId: widget.accountId,
                accountName: name,
              ),
            ),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final initialLoading = _loading && account == null;
          final initialError = _error != null && account == null;
          final isWide = constraints.maxWidth >= 760;
          final maxContent = isWide ? 1180.0 : 980.0;
          final contentWidth = math.min(constraints.maxWidth, maxContent);
          final side = (constraints.maxWidth - contentWidth) / 2;
          final innerWidth = math.max(0.0, contentWidth - 24);
          final sidebarWidth = isWide
              ? (innerWidth * 0.33).clamp(280.0, 340.0)
              : innerWidth;
          final postsWidth = isWide
              ? math.max(0.0, innerWidth - sidebarWidth - 14)
              : innerWidth;
          final columns = _columnsFor(postsWidth);

          if (initialError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: _profileError(context, _error!),
              ),
            );
          }

          final profileWidget = initialLoading
              ? _profileSkeleton(context)
              : _profileCard(context);
          final postsWidget = initialLoading
              ? _postsSkeleton(context, columns)
              : _postsPane(context, columns, scrollable: isWide);

          return _Refreshable(
            onRefresh: _load,
            child: isWide
                ? Padding(
                    padding: EdgeInsets.fromLTRB(
                      side + 12,
                      10,
                      side + 12,
                      16,
                    ),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        SizedBox(
                          width: sidebarWidth,
                          child: SingleChildScrollView(
                            padding: EdgeInsets.zero,
                            child: SizedBox(
                              width: double.infinity,
                              child: profileWidget,
                            ),
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(child: postsWidget),
                      ],
                    ),
                  )
                : ListView(
                    padding: EdgeInsets.fromLTRB(
                      side + 12,
                      8,
                      side + 12,
                      20,
                    ),
                    children: [
                      profileWidget,
                      const SizedBox(height: 8),
                      postsWidget,
                    ],
                  ),
          );
        },
      ),
    );
  }
}

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow =>
      _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);

class _Refreshable extends StatefulWidget {
  const _Refreshable({required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;
  @override
  State<_Refreshable> createState() => _RefreshableState();
}

class _RefreshableState extends State<_Refreshable> {
  bool _busy = false;
  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels < -40 && !_busy) _run();
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_busy)
            const Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(child: ProgressRing(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}
