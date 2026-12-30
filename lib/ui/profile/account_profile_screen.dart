import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../chat/chat_room_screen.dart';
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

class _AccountProfileScreenState extends State<AccountProfileScreen> {
  Map<String, dynamic>? _account;
  List<Map<String, dynamic>> _posts = [];
  int? _postsTotal;
  Map<String, dynamic>? _live;
  bool _loading = true;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final results = await Future.wait([
        api.get('accounts/${widget.accountId}'),
        api.get('accounts/${widget.accountId}/posts', query: {'limit': '50'}),
        fetchActiveLiveForAccount(api, widget.accountId),
      ]);
      if (!mounted) return;
      final account = results[0] is Map ? results[0]['account'] : null;
      final posts = results[1] is Map ? results[1]['data'] : null;
      final total = results[1] is Map ? results[1]['total'] : null;
      final live = results[2];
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

  Widget _profileSkeleton(BuildContext context) {
    final color = _schemeOf(context).surfaceContainerHighest;
    Widget bar(double width, double height) => Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
    Widget statSkeleton() => Column(
      mainAxisSize: MainAxisSize.min,
      children: [bar(22, 15), const SizedBox(height: 5), bar(54, 10)],
    );
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      width: 56,
                      height: 56,
                      decoration: BoxDecoration(
                        color: color,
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
                bar(150, 16),
                const SizedBox(height: 6),
                bar(84, 12),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Expanded(
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Container(
                        height: 44,
                        decoration: BoxDecoration(
                          color: color,
                          borderRadius: BorderRadius.circular(22),
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _profileError(BuildContext context, String message) {
    final scheme = _schemeOf(context);
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: Card(
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.cloud_off_outlined,
                  size: 38,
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
                      const Icon(Icons.refresh_rounded, size: 18),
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
    }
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

  Future<void> _openPost(Map<String, dynamic> post) async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) =>
            PostDetailScreen(postId: post['post_id'] as int, initial: post),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final account = _account;
    final token = context.read<AuthStore>().api.accessToken;
    final headers = token == null
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    final type = account?['type_code'] as String?;
    final name = accountName(account) == 'Akun'
        ? (widget.initialName ?? UiText.t(context, 'Profil'))
        : accountName(account);
    final showType = type != null && type != 'personal';
    final typeLabel = businessTypeName(
      context,
      type,
      '${account?['type_label'] ?? ''}',
    );
    final handleText = showType
        ? '@${account?['handle'] ?? ''} · $typeLabel'
        : '@${account?['handle'] ?? ''}';
    return AppScaffold(
      appBar: AppBar(
        title: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 956),
            child: Row(
              children: [
                SizedBox(
                  width: 56,
                  child: Tooltip(
                    message: MaterialLocalizations.of(
                      context,
                    ).backButtonTooltip,
                    child: IconButton(
                      icon: const Icon(Icons.arrow_back),
                      onPressed: () => Navigator.of(context).maybePop(),
                    ),
                  ),
                ),
                Expanded(
                  child: Text(
                    name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                Tooltip(
                  message: UiText.t(context, 'Laporkan akun'),
                  child: IconButton(
                    icon: const Icon(Icons.flag_outlined),
                    onPressed: () => showReportAccountDialog(
                      context,
                      accountId: widget.accountId,
                      accountName: name,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final contentWidth = math.min(constraints.maxWidth, 980.0);
          final side = (constraints.maxWidth - contentWidth) / 2;
          final innerWidth = contentWidth - 24;
          final columns = innerWidth >= 880 ? 5 : (innerWidth >= 600 ? 4 : 3);
          final initialLoading = _loading && account == null;
          final initialError = _error != null && account == null;
          return _Refreshable(
            onRefresh: _load,
            child: ListView(
              padding: EdgeInsets.fromLTRB(side + 12, 12, side + 12, 24),
              children: [
                if (initialLoading)
                  _profileSkeleton(context)
                else if (initialError)
                  _profileError(context, _error!)
                else
                  Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 720),
                      child: Card(
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(14, 14, 14, 12),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                crossAxisAlignment: CrossAxisAlignment.center,
                                children: [
                                  if (_live != null)
                                    LiveProfileRing(
                                      onTap: _openLive,
                                      label: UiText.t(context, 'Sedang live'),
                                      child: AccountAvatar(
                                        account: account,
                                        radius: 28,
                                        token: token,
                                        fallbackIcon: typeIcon(type),
                                        backgroundColor: typeColor(
                                          context,
                                          type,
                                        ).withValues(alpha: 0.15),
                                        foregroundColor: typeColor(
                                          context,
                                          type,
                                        ),
                                      ),
                                    )
                                  else
                                    AccountAvatar(
                                      account: account,
                                      radius: 28,
                                      token: token,
                                      fallbackIcon: typeIcon(type),
                                      backgroundColor: typeColor(
                                        context,
                                        type,
                                      ).withValues(alpha: 0.15),
                                      foregroundColor: typeColor(context, type),
                                    ),
                                  const SizedBox(width: 12),
                                  Expanded(
                                    child: ProfileStats(
                                      posts: _postsTotal ?? _posts.length,
                                      followers:
                                          (account?['followers_count'] as num?)
                                              ?.toInt() ??
                                          0,
                                      following:
                                          (account?['following_count'] as num?)
                                              ?.toInt() ??
                                          0,
                                      onFollowersTap: () =>
                                          Navigator.of(context).push(
                                            FluentPageRoute<void>(
                                              builder: (_) => FollowListScreen(
                                                accountId: widget.accountId,
                                                initialTab: 0,
                                                accountName: name,
                                                followersCount:
                                                    (account?['followers_count']
                                                            as num?)
                                                        ?.toInt() ??
                                                    0,
                                                followingCount:
                                                    (account?['following_count']
                                                            as num?)
                                                        ?.toInt() ??
                                                    0,
                                              ),
                                            ),
                                          ),
                                      onFollowingTap: () =>
                                          Navigator.of(context).push(
                                            FluentPageRoute<void>(
                                              builder: (_) => FollowListScreen(
                                                accountId: widget.accountId,
                                                initialTab: 1,
                                                accountName: name,
                                                followersCount:
                                                    (account?['followers_count']
                                                            as num?)
                                                        ?.toInt() ??
                                                    0,
                                                followingCount:
                                                    (account?['following_count']
                                                            as num?)
                                                        ?.toInt() ??
                                                    0,
                                              ),
                                            ),
                                          ),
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
                                        label: UiText.t(
                                          context,
                                          'Terverifikasi',
                                        ),
                                        child: Icon(
                                          Icons.verified,
                                          size: 14,
                                          color: context.sekitar.success,
                                        ),
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                              const SizedBox(height: 1),
                              Semantics(
                                container: true,
                                child: Text(
                                  handleText,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: _schemeOf(context).onSurfaceVariant,
                                  ),
                                ),
                              ),
                              if ('${account?['bio'] ?? ''}'
                                  .trim()
                                  .isNotEmpty) ...[
                                const SizedBox(height: 6),
                                Semantics(
                                  container: true,
                                  child: ExpandableBio('${account?['bio']}'),
                                ),
                              ],
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: _chat,
                                      child: Row(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          const Icon(
                                            Icons.chat_bubble_outline,
                                            size: 18,
                                          ),
                                          const SizedBox(width: 6),
                                          Text(
                                            UiText.t(context, 'Kirim pesan'),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ),
                                  if (account != null &&
                                      account['is_self'] != true) ...[
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: FollowButton(
                                        accountId: widget.accountId,
                                        initialFollowing:
                                            account['is_following'] == true,
                                        onChanged: _applyFollowResult,
                                      ),
                                    ),
                                  ],
                                ],
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                if (!initialError) ...[
                  const SizedBox(height: 8),
                  if (_loading)
                    const Padding(
                      padding: EdgeInsets.all(32),
                      child: Center(child: ProgressRing()),
                    )
                  else if (_error != null)
                    _profileError(context, _error!)
                  else if (_posts.isEmpty)
                    Padding(
                      padding: const EdgeInsets.all(32),
                      child: Center(
                        child: Text(UiText.t(context, 'Belum ada post')),
                      ),
                    )
                  else
                    GridView.builder(
                      shrinkWrap: true,
                      physics: const NeverScrollableScrollPhysics(),
                      gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                        crossAxisCount: columns,
                        crossAxisSpacing: 2,
                        mainAxisSpacing: 2,
                      ),
                      itemCount: _posts.length,
                      itemBuilder: (context, index) {
                        final post = _posts[index];
                        final media = post['media'];
                        final first = media is List && media.isNotEmpty
                            ? media.first
                            : null;
                        final caption = '${post['caption'] ?? ''}'.trim();
                        return Semantics(
                          button: true,
                          label: caption.isEmpty
                              ? UiText.t(context, 'Post')
                              : '${UiText.t(context, 'Post')}: $caption',
                          child: GestureDetector(
                            onTap: () => _openPost(post),
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(6),
                              child: first is Map
                                  ? AppNetworkImage(
                                      url: AppConfig.absoluteUrl(
                                        '${first['url'] ?? ''}',
                                      ),
                                      headers: headers,
                                      fit: BoxFit.cover,
                                      lowQuality: true,
                                      thumbnailWidth: 240,
                                      errorWidget: const ColoredBox(
                                        color: const Color(0x1F000000),
                                        child: Icon(Icons.image_not_supported),
                                      ),
                                    )
                                  : Container(
                                      color: const Color(0x1F000000),
                                      padding: const EdgeInsets.all(6),
                                      child: Text(
                                        '${post['caption'] ?? ''}',
                                        maxLines: 4,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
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
