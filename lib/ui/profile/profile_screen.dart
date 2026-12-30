import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../core/client_platform.dart';
import '../../state/auth_store.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../feed/create_post_screen.dart';
import '../feed/post_detail_screen.dart';
import '../feed/saved_posts_screen.dart';
import '../../services/live_host_service.dart';
import '../../services/live_status.dart';
import '../live/live_host_screen.dart';
import '../live/live_widgets.dart';
import '../notifications/notifications_screen.dart';
import '../business/order_history_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/ad_banner_slot.dart';
import 'channels_screen.dart';
import 'referral_screen.dart';
import '../business/events_screen.dart';
import 'affiliate_screen.dart';
import '../widgets/app_network_image.dart';
import '../widgets/expandable_bio.dart';
import '../widgets/photo_viewer.dart';
import '../widgets/profile_stats.dart';
import 'business_location_screen.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';
import '../auth/qr_scan_screen.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key, this.active = true});

  final bool active;

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<Map<String, dynamic>> _posts = [];
  Map<String, dynamic>? _live;
  bool _loading = true;
  int? _loadedAccountId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = context.watch<AuthStore>().activeAccount;
    final id = active?['account_id'] as int?;
    if (id != _loadedAccountId && widget.active) {
      _loadedAccountId = id;
      _load(id);
    }
  }

  @override
  void didUpdateWidget(covariant ProfileScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      final id = context.read<AuthStore>().activeAccount?['account_id'] as int?;
      if (id != _loadedAccountId || _posts.isEmpty) {
        _loadedAccountId = id;
        _load(id);
      }
    }
  }

  Future<void> _load(int? accountId) async {
    if (accountId == null) {
      setState(() {
        _posts = [];
        _live = null;
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final api = context.read<AuthStore>().api;
      final results = await Future.wait([
        api.get('accounts/$accountId/posts', query: {'limit': '50'}),
        fetchActiveLiveForAccount(api, accountId),
      ]);
      if (!mounted || _loadedAccountId != accountId) return;
      final data = results[0];
      final live = results[1];
      setState(() {
        _posts = data is Map && data['data'] is List
            ? (data['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
                  .toList()
            : [];
        _live = live is Map ? Map<String, dynamic>.from(live) : null;
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openOwnLive() async {
    final live = _live;
    final account = context.read<AuthStore>().activeAccount;
    if (live == null || account == null) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
        builder: (_) => LiveHostScreen(
          account: account,
          initialLive: live,
          resumeSession: true,
        ),
      ),
    );
    if (mounted) {
      _loadedAccountId = null;
      didChangeDependencies();
    }
  }

  Future<void> _switchAccount() async {
    final auth = context.read<AuthStore>();
    final selected = await showAppSheet(
      context: context,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(
            maxHeight: MediaQuery.sizeOf(sheetContext).height * 0.62,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 4),
                child: Text(
                  UiText.t(sheetContext, 'Pilih akun'),
                  style: const TextStyle(
                    fontSize: 16,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    for (final account in auth.accounts)
                      ListTile(
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 16,
                        ),
                        leading: AccountTypeAvatar(
                          account: account,
                          radius: 18,
                          token: auth.api.accessToken,
                          showBadge: true,
                        ),
                        title: Text(
                          '${account['display_name'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        subtitle: Text(
                          '@${account['handle'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(fontSize: 11.5),
                        ),
                        trailing: account['account_id'] == auth.activeAccountId
                            ? const Icon(Icons.check, size: 20)
                            : null,
                        onPressed: () => Navigator.of(
                          sheetContext,
                        ).pop(account['account_id']),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
    if (selected is int && mounted) {
      await auth.switchAccount(selected);
    }
  }

  Future<void> _openPost(Map<String, dynamic> post) async {
    final result = await Navigator.of(context).push<Object?>(
      FluentPageRoute<Object?>(
        builder: (_) =>
            PostDetailScreen(postId: post['post_id'] as int, initial: post),
      ),
    );
    if (!mounted) return;
    if (result is Map && result['action'] == 'deleted') {
      setState(() {
        _posts.removeWhere((item) => item['post_id'] == post['post_id']);
      });
      return;
    }
    try {
      final data = await context.read<AuthStore>().api.get(
        'posts/${post['post_id']}',
      );
      if (!mounted || data is! Map || data['post'] is! Map) return;
      final fresh = Map<String, dynamic>.from(data['post'] as Map);
      setState(() {
        final index = _posts.indexWhere(
          (item) => item['post_id'] == post['post_id'],
        );
        if (index >= 0) _posts[index] = fresh;
      });
    } catch (_) {
      // Keep the grid image if the refresh fails.
    }
  }

  Future<void> _openProfilePhoto(
    Map<String, dynamic>? account,
    String? token,
  ) async {
    final mediaId = account?['avatar_media_id'];
    if (mediaId is! int) return;
    final headers = token == null || token.isEmpty
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    await showPhotoViewer(
      context,
      url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
      headers: headers,
    );
  }

  Future<void> _editProfile() async {
    final changed = await Navigator.of(
      context,
    ).push<bool>(FluentPageRoute(builder: (_) => const EditProfileScreen()));
    if (changed == true && mounted) {
      _loadedAccountId = null;
      didChangeDependencies();
    }
  }

  Future<void> _openBusinessSettings() async {
    final auth = context.read<AuthStore>();
    final account = auth.activeAccount;
    if (account == null) return;
    final changed = await Navigator.of(context).push<bool>(
      FluentPageRoute(
        builder: (_) =>
            BusinessLocationScreen(accountId: account['account_id'] as int),
      ),
    );
    if (changed == true && mounted) {
      await auth.refresh();
      _loadedAccountId = null;
      didChangeDependencies();
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final account = auth.activeAccount;
    final type = account?['type_code'] as String?;
    final token = auth.api.accessToken;
    final headers = token == null
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    return AppScaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).profileTitle),
        actions: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              Tooltip(
                message: UiText.t(context, 'Notifikasi'),
                child: IconButton(
                  icon: const Icon(Icons.notifications_none),
                  onPressed: () async {
                    await Navigator.of(context).push(
                      FluentPageRoute<void>(
                        builder: (_) => const NotificationsScreen(),
                      ),
                    );
                    if (context.mounted) {
                      await context.read<AuthStore>().refresh();
                    }
                  },
                ),
              ),
              if (auth.unreadNotifications > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 5,
                      vertical: 1,
                    ),
                    decoration: BoxDecoration(
                      color: _schemeOf(context).error,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Text(
                      auth.unreadNotifications > 9
                          ? '9+'
                          : '${auth.unreadNotifications}',
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
            ],
          ),
          _ProfileMenuButton(
            tooltip: UiText.t(context, 'Menu profil'),
            entries: [
              _ProfileMenuEntry(
                value: 'history',
                icon: Icons.history,
                label: UiText.t(context, 'Riwayat order'),
              ),
              _ProfileMenuEntry(
                value: 'saved',
                icon: Icons.bookmark_border,
                label: UiText.t(context, 'Post disimpan'),
              ),
              _ProfileMenuEntry(
                value: 'channels',
                icon: Icons.campaign_outlined,
                label: UiText.t(context, 'Saluran'),
              ),
              _ProfileMenuEntry(
                value: 'referral',
                icon: Icons.card_giftcard_outlined,
                label: UiText.t(context, 'Undang teman'),
              ),
              _ProfileMenuEntry(
                value: 'affiliate',
                icon: Icons.campaign_outlined,
                label: UiText.t(context, 'Program affiliate'),
              ),
              _ProfileMenuEntry(
                value: 'events',
                icon: Icons.event_outlined,
                label: UiText.t(context, 'Event sekitar'),
              ),
              if (!isDesktopClient)
                _ProfileMenuEntry(
                  value: 'qrlogin',
                  icon: Icons.qr_code_scanner,
                  label: UiText.t(context, 'Pindai QR Login'),
                ),
              _ProfileMenuEntry(
                value: 'switch',
                icon: Icons.switch_account_outlined,
                label: UiText.t(context, 'Ganti akun'),
              ),
              if (type == 'personal')
                _ProfileMenuEntry(
                  value: 'edit',
                  icon: Icons.edit_outlined,
                  label: UiText.t(context, 'Edit profil'),
                ),
              if (type != 'personal')
                _ProfileMenuEntry(
                  value: 'business',
                  icon: Icons.storefront_outlined,
                  label: UiText.t(context, 'Pengaturan usaha'),
                ),
              _ProfileMenuEntry(
                value: 'settings',
                icon: Icons.settings_outlined,
                label: UiText.t(context, 'Setelan'),
              ),
            ],
            onSelected: (value) {
              switch (value) {
                case 'history':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(
                      builder: (_) => const OrderHistoryScreen(),
                    ),
                  );
                  break;
                case 'saved':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(
                      builder: (_) => const SavedPostsScreen(),
                    ),
                  );
                  break;
                case 'switch':
                  _switchAccount();
                  break;
                case 'edit':
                  _editProfile();
                  break;
                case 'business':
                  _openBusinessSettings();
                  break;
                case 'qrlogin':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(builder: (_) => const QrScanScreen()),
                  );
                  break;
                case 'channels':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(
                      builder: (_) => const ChannelsScreen(),
                    ),
                  );
                  break;
                case 'referral':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(
                      builder: (_) => const ReferralScreen(),
                    ),
                  );
                  break;
                case 'affiliate':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(
                      builder: (_) => const AffiliateScreen(),
                    ),
                  );
                  break;
                case 'events':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(builder: (_) => const EventsScreen()),
                  );
                  break;
                case 'settings':
                  Navigator.of(context).push(
                    FluentPageRoute<void>(
                      builder: (innerContext) => AppScaffold(
                        appBar: AppBar(
                          leading: IconButton(
                            icon: const Icon(Icons.arrow_back),
                            onPressed: () =>
                                Navigator.of(innerContext).maybePop(),
                          ),
                          title: Text(
                            AppLocalizations.of(innerContext).settingsTitle,
                          ),
                        ),
                        body: const SettingsScreen(),
                      ),
                    ),
                  );
                  break;
              }
            },
          ),
        ],
      ),
      backgroundColor: FluentTheme.of(context).micaBackgroundColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final contentWidth = math.min(constraints.maxWidth, 980.0);
          final side = (constraints.maxWidth - contentWidth) / 2;
          final columns = contentWidth >= 900
              ? 5
              : (contentWidth >= 620 ? 4 : 3);
          final activeId = auth.activeAccount?['account_id'] as int?;
          final otherBusiness = auth.accounts.any(
            (item) =>
                item['account_id'] != activeId &&
                '${item['type_code']}' != 'personal' &&
                item['is_active'] == true,
          );
          final showType = type != null && type != 'personal';
          final typeLabel = businessTypeName(
            context,
            type,
            '${account?['type_label'] ?? ''}',
          );
          final handleText = showType
              ? '@${account?['handle'] ?? ''} · $typeLabel'
              : '@${account?['handle'] ?? ''}';
          return _Refreshable(
            onRefresh: () async {
              await auth.refresh();
              await _load(auth.activeAccount?['account_id'] as int?);
            },
            child: ListView(
              padding: EdgeInsets.fromLTRB(side, 0, side, 24),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: _live != null
                                  ? _openOwnLive
                                  : () => _openProfilePhoto(account, token),
                              child: _live != null
                                  ? LiveProfileRing(
                                      onTap: _openOwnLive,
                                      label: UiText.t(context, 'Sedang live'),
                                      size: 62,
                                      child: AccountTypeAvatar(
                                        account: account,
                                        radius: 23,
                                        token: token,
                                        showBadge: true,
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
                                  : AccountTypeAvatar(
                                      account: account,
                                      radius: 23,
                                      token: token,
                                      showBadge: true,
                                      backgroundColor: typeColor(
                                        context,
                                        type,
                                      ).withValues(alpha: 0.15),
                                      foregroundColor: typeColor(context, type),
                                    ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ProfileStats(
                                posts: _posts.length,
                                followers:
                                    (account?['followers_count'] as num?)
                                        ?.toInt() ??
                                    0,
                                following:
                                    (account?['following_count'] as num?)
                                        ?.toInt() ??
                                    0,
                                onFollowersTap: activeId == null
                                    ? null
                                    : () => Navigator.of(context).push(
                                        FluentPageRoute<void>(
                                          builder: (_) => FollowListScreen(
                                            accountId: activeId,
                                            initialTab: 0,
                                            accountName: accountName(account),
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
                                onFollowingTap: activeId == null
                                    ? null
                                    : () => Navigator.of(context).push(
                                        FluentPageRoute<void>(
                                          builder: (_) => FollowListScreen(
                                            accountId: activeId,
                                            initialTab: 1,
                                            accountName: accountName(account),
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
                        const SizedBox(height: 4),
                        Semantics(
                          container: true,
                          child: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  accountName(account),
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (account?['verified'] == true) ...[
                                const SizedBox(width: 4),
                                Icon(
                                  Icons.verified,
                                  size: 15,
                                  color: context.sekitar.success,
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
                              fontSize: 12,
                              color: _schemeOf(context).onSurfaceVariant,
                            ),
                          ),
                        ),
                        if (_live != null) ...[
                          const SizedBox(height: 8),
                          Row(
                            children: [
                              Semantics(
                                container: true,
                                label: UiText.t(context, 'Sedang live'),
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    Container(
                                      width: 8,
                                      height: 8,
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: context.sekitar.accent,
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      UiText.t(context, 'Sedang live'),
                                      style: TextStyle(
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                        color: context.sekitar.accent,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              Button(
                                onPressed: _openOwnLive,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.tune, size: 16),
                                    const SizedBox(width: 6),
                                    Text(
                                      UiText.t(context, 'Kelola live'),
                                      style: const TextStyle(fontSize: 12.5),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ],
                        if ('${account?['bio'] ?? ''}'.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Semantics(
                            container: true,
                            child: ExpandableBio('${account?['bio']}'),
                          ),
                        ],
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 44),
                              child: Button(
                                onPressed: () async {
                                  await Navigator.of(context).push(
                                    FluentPageRoute<void>(
                                      builder: (_) => const CreatePostScreen(),
                                    ),
                                  );
                                  if (mounted) {
                                    await auth.refresh();
                                    await _load(
                                      auth.activeAccount?['account_id'] as int?,
                                    );
                                  }
                                },
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const Icon(Icons.add, size: 15),
                                    const SizedBox(width: 6),
                                    Text(UiText.t(context, 'Buat post')),
                                  ],
                                ),
                              ),
                            ),
                            if (auth.accounts.length > 1)
                              ConstrainedBox(
                                constraints: const BoxConstraints(
                                  minHeight: 44,
                                ),
                                child: Button(
                                  onPressed: _switchAccount,
                                  style: const ButtonStyle(
                                    padding: WidgetStatePropertyAll(
                                      EdgeInsets.symmetric(
                                        horizontal: 8,
                                        vertical: 4,
                                      ),
                                    ),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const Icon(
                                        Icons.switch_account_outlined,
                                        size: 15,
                                      ),
                                      const SizedBox(width: 5),
                                      Text(
                                        otherBusiness
                                            ? UiText.t(
                                                context,
                                                'Ganti ke bisnis',
                                              )
                                            : UiText.t(context, 'Ganti akun'),
                                        style: const TextStyle(fontSize: 11.5),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                Padding(
                  padding: EdgeInsets.zero,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const SizedBox(height: 4),
                      if (_loading)
                        const Padding(
                          padding: EdgeInsets.all(32),
                          child: Center(child: ProgressRing()),
                        )
                      else if (_posts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
                          child: Column(
                            children: [
                              Icon(
                                Icons.photo_library_outlined,
                                size: 40,
                                color: _schemeOf(context).onSurfaceVariant,
                              ),
                              const SizedBox(height: 8),
                              Text(
                                UiText.t(context, 'Belum ada post'),
                                style: const TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                              const SizedBox(height: 2),
                              Text(
                                UiText.t(
                                  context,
                                  'Post yang Anda buat akan tampil di sini.',
                                ),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: _schemeOf(context).onSurfaceVariant,
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          gridDelegate:
                              SliverGridDelegateWithFixedCrossAxisCount(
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
                                  borderRadius: BorderRadius.zero,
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
                                            child: Icon(
                                              Icons.image_not_supported,
                                            ),
                                          ),
                                        )
                                      : Container(
                                          color: const Color(0x1F000000),
                                          padding: const EdgeInsets.all(6),
                                          child: Text(
                                            '${post['caption'] ?? ''}',
                                            maxLines: 4,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 11.5,
                                            ),
                                          ),
                                        ),
                                ),
                              ),
                            );
                          },
                        ),
                    ],
                  ),
                ),
                AdBannerSlot(active: widget.active),
              ],
            ),
          );
        },
      ),
    );
  }
}

class _ProfileMenuEntry {
  const _ProfileMenuEntry({
    required this.value,
    required this.icon,
    required this.label,
  });
  final String value;
  final IconData icon;
  final String label;
}

class _ProfileMenuButton extends StatefulWidget {
  const _ProfileMenuButton({
    required this.tooltip,
    required this.entries,
    required this.onSelected,
  });
  final String tooltip;
  final List<_ProfileMenuEntry> entries;
  final ValueChanged<String> onSelected;

  @override
  State<_ProfileMenuButton> createState() => _ProfileMenuButtonState();
}

class _ProfileMenuButtonState extends State<_ProfileMenuButton> {
  final FlyoutController _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Tooltip(
      message: widget.tooltip,
      child: FlyoutTarget(
        controller: _controller,
        child: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(Icons.more_vert, size: 20),
          onPressed: () => _controller.showFlyout<void>(
            placementMode: FlyoutPlacementMode.bottomRight,
            builder: (context) => MenuFlyout(
              items: [
                for (final entry in widget.entries)
                  MenuFlyoutItem(
                    leading: Icon(entry.icon, size: 16),
                    text: Text(entry.label),
                    onPressed: () {
                      _controller.close();
                      widget.onSelected(entry.value);
                    },
                  ),
              ],
            ),
          ),
        ),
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
