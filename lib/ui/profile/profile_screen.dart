import 'dart:math' as math;

import 'package:flutter/material.dart';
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
      MaterialPageRoute<void>(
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
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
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
                      fontSize: 16, fontWeight: FontWeight.w700),
                ),
              ),
              Flexible(
                child: ListView(
                  shrinkWrap: true,
                  padding: const EdgeInsets.only(bottom: 8),
                  children: [
                    for (final account in auth.accounts)
                      ListTile(
                        dense: true,
                        visualDensity: VisualDensity.compact,
                        contentPadding:
                            const EdgeInsets.symmetric(horizontal: 16),
                        minVerticalPadding: 2,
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
                        onTap: () =>
                            Navigator.of(sheetContext).pop(account['account_id']),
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
      MaterialPageRoute<Object?>(
        builder: (_) => PostDetailScreen(
          postId: post['post_id'] as int,
          initial: post,
        ),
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
      final data =
          await context.read<AuthStore>().api.get('posts/${post['post_id']}');
      if (!mounted || data is! Map || data['post'] is! Map) return;
      final fresh = Map<String, dynamic>.from(data['post'] as Map);
      setState(() {
        final index =
            _posts.indexWhere((item) => item['post_id'] == post['post_id']);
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
    final changed = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const EditProfileScreen()),
    );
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
      MaterialPageRoute(
        builder: (_) => BusinessLocationScreen(
          accountId: account['account_id'] as int,
        ),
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
    return Scaffold(
      appBar: AppBar(
        title: Text(AppLocalizations.of(context).profileTitle),
        actions: [
          Stack(
            clipBehavior: Clip.none,
            children: [
              IconButton(
                icon: const Icon(Icons.notifications_none),
                visualDensity: VisualDensity.compact,
                tooltip: UiText.t(context, 'Notifikasi'),
                onPressed: () async {
                  await Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const NotificationsScreen(),
                    ),
                  );
                  if (context.mounted) {
                    await context.read<AuthStore>().refresh();
                  }
                },
              ),
              if (auth.unreadNotifications > 0)
                Positioned(
                  right: 8,
                  top: 8,
                  child: Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.error,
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
          PopupMenuButton<String>(
            tooltip: UiText.t(context, 'Menu profil'),
            onSelected: (value) {
              switch (value) {
                case 'history':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const OrderHistoryScreen(),
                    ),
                  );
                  break;
                case 'saved':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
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
                    MaterialPageRoute<void>(
                      builder: (_) => const QrScanScreen(),
                    ),
                  );
                  break;
                case 'channels':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ChannelsScreen(),
                    ),
                  );
                  break;
                case 'referral':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const ReferralScreen(),
                    ),
                  );
                  break;
                case 'affiliate':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AffiliateScreen(),
                    ),
                  );
                  break;
                case 'events':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const EventsScreen(),
                    ),
                  );
                  break;
                case 'settings':
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(
                          title:
                              Text(AppLocalizations.of(context).settingsTitle),
                        ),
                        body: const SettingsScreen(),
                      ),
                    ),
                  );
                  break;
              }
            },
            itemBuilder: (menuContext) => [
              PopupMenuItem(
                value: 'history',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.history, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Riwayat order')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'saved',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.bookmark_border, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Post disimpan')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'channels',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.campaign_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Saluran')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'referral',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.card_giftcard_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Undang teman')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'affiliate',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.campaign_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Program affiliate')),
                  ],
                ),
              ),
              PopupMenuItem(
                value: 'events',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.event_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Event sekitar')),
                  ],
                ),
              ),
              if (!isDesktopClient)
                PopupMenuItem(
                  value: 'qrlogin',
                  height: 40,
                  child: Row(
                    children: [
                      const Icon(Icons.qr_code_scanner, size: 18),
                      const SizedBox(width: 10),
                      Text(UiText.t(menuContext, 'Pindai QR Login')),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'switch',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.switch_account_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Ganti akun')),
                  ],
                ),
              ),
              if (type == 'personal')
                PopupMenuItem(
                  value: 'edit',
                  height: 40,
                  child: Row(
                    children: [
                      const Icon(Icons.edit_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(UiText.t(menuContext, 'Edit profil')),
                    ],
                  ),
                ),
              if (type != 'personal')
                PopupMenuItem(
                  value: 'business',
                  height: 40,
                  child: Row(
                    children: [
                      const Icon(Icons.storefront_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(UiText.t(menuContext, 'Pengaturan usaha')),
                    ],
                  ),
                ),
              PopupMenuItem(
                value: 'settings',
                height: 40,
                child: Row(
                  children: [
                    const Icon(Icons.settings_outlined, size: 18),
                    const SizedBox(width: 10),
                    Text(UiText.t(menuContext, 'Setelan')),
                  ],
                ),
              ),
            ],
          ),
        ],
      ),
      backgroundColor: Theme.of(context).scaffoldBackgroundColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final contentWidth = math.min(constraints.maxWidth, 980.0);
          final side = (constraints.maxWidth - contentWidth) / 2;
          final columns =
              contentWidth >= 900 ? 5 : (contentWidth >= 620 ? 4 : 3);
          final activeId = auth.activeAccount?['account_id'] as int?;
          final otherBusiness = auth.accounts.any((item) =>
              item['account_id'] != activeId &&
              '${item['type_code']}' != 'personal' &&
              item['is_active'] == true);
          final showType = type != null && type != 'personal';
          final typeLabel = businessTypeName(
            context,
            type,
            '${account?['type_label'] ?? ''}',
          );
          final handleText = showType
              ? '@${account?['handle'] ?? ''} · $typeLabel'
              : '@${account?['handle'] ?? ''}';
          return RefreshIndicator(
            onRefresh: () async {
              await auth.refresh();
              await _load(auth.activeAccount?['account_id'] as int?);
            },
            child: ListView(
              padding: EdgeInsets.fromLTRB(side, 0, side, 24),
              children: [
                Card(
                  margin: EdgeInsets.zero,
                  shape: const RoundedRectangleBorder(
                    borderRadius: BorderRadius.zero,
                  ),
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
                                        backgroundColor: typeColor(context, type)
                                            .withValues(alpha: 0.15),
                                        foregroundColor: typeColor(context, type),
                                      ),
                                    )
                                  : AccountTypeAvatar(
                                      account: account,
                                      radius: 23,
                                      token: token,
                                      showBadge: true,
                                      backgroundColor: typeColor(context, type)
                                          .withValues(alpha: 0.15),
                                      foregroundColor: typeColor(context, type),
                                    ),
                            ),
                            const SizedBox(width: 10),
                            Expanded(
                              child: ProfileStats(
                                posts: _posts.length,
                                followers: (account?['followers_count'] as num?)
                                        ?.toInt() ??
                                    0,
                                following: (account?['following_count'] as num?)
                                        ?.toInt() ??
                                    0,
                                onFollowersTap: activeId == null
                                    ? null
                                    : () => Navigator.of(context).push(
                                          MaterialPageRoute<void>(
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
                                          MaterialPageRoute<void>(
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
                              color: Theme.of(context)
                                  .colorScheme
                                  .onSurfaceVariant,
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
                              TextButton.icon(
                                onPressed: _openOwnLive,
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8),
                                  visualDensity: VisualDensity.compact,
                                ),
                                icon: const Icon(Icons.tune, size: 16),
                                label: Text(
                                  UiText.t(context, 'Kelola live'),
                                  style: const TextStyle(fontSize: 12.5),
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
                              child: FilledButton.tonalIcon(
                                onPressed: () async {
                                  await Navigator.of(context).push(
                                    MaterialPageRoute<void>(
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
                                style: FilledButton.styleFrom(
                                  minimumSize: const Size(0, 44),
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 10),
                                  shape: const StadiumBorder(),
                                  visualDensity: VisualDensity.compact,
                                  textStyle: const TextStyle(
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                icon: const Icon(Icons.add, size: 15),
                                label: Text(UiText.t(context, 'Buat post')),
                              ),
                            ),
                            if (auth.accounts.length > 1)
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 44),
                                child: ActionChip(
                                  shape: const StadiumBorder(),
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.padded,
                                  padding:
                                      const EdgeInsets.symmetric(horizontal: 6),
                                  labelPadding:
                                      const EdgeInsets.only(left: 2, right: 4),
                                  avatar: const Icon(
                                    Icons.switch_account_outlined,
                                    size: 15,
                                  ),
                                  label: Text(
                                    otherBusiness
                                        ? UiText.t(context, 'Ganti ke bisnis')
                                        : UiText.t(context, 'Ganti akun'),
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                                  onPressed: _switchAccount,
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
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (_posts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(24, 48, 24, 32),
                          child: Column(
                            children: [
                              Icon(
                                Icons.photo_library_outlined,
                                size: 40,
                                color: Theme.of(context)
                                    .colorScheme
                                    .onSurfaceVariant,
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
                                UiText.t(context,
                                    'Post yang Anda buat akan tampil di sini.'),
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 12,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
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
                              child: InkWell(
                                onTap: () => _openPost(post),
                                child: ClipRRect(
                                  borderRadius: BorderRadius.zero,
                                  child: first is Map
                                      ? AppNetworkImage(
                                          url: AppConfig.absoluteUrl(
                                              '${first['url'] ?? ''}'),
                                          headers: headers,
                                          fit: BoxFit.cover,
                                          lowQuality: true,
                                          thumbnailWidth: 240,
                                          errorWidget: const ColoredBox(
                                            color: Colors.black12,
                                            child:
                                                Icon(Icons.image_not_supported),
                                          ),
                                        )
                                      : Container(
                                          color: Colors.black12,
                                          padding: const EdgeInsets.all(6),
                                          child: Text(
                                            '${post['caption'] ?? ''}',
                                            maxLines: 4,
                                            overflow: TextOverflow.ellipsis,
                                            style:
                                                const TextStyle(fontSize: 11.5),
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
