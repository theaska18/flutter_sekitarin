import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../state/auth_store.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/business_types.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../feed/create_post_screen.dart';
import '../feed/post_detail_screen.dart';
import '../feed/saved_posts_screen.dart';
import '../notifications/notifications_screen.dart';
import '../business/order_history_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/expandable_bio.dart';
import '../widgets/photo_viewer.dart';
import '../widgets/profile_stats.dart';
import 'business_location_screen.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  int? _loadedAccountId;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final active = context.watch<AuthStore>().activeAccount;
    final id = active?['account_id'] as int?;
    if (id != _loadedAccountId) {
      _loadedAccountId = id;
      _load(id);
    }
  }

  Future<void> _load(int? accountId) async {
    if (accountId == null) {
      setState(() {
        _posts = [];
        _loading = false;
      });
      return;
    }
    setState(() => _loading = true);
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .get('accounts/$accountId/posts', query: {'limit': '50'});
      if (!mounted || _loadedAccountId != accountId) return;
      setState(() {
        _posts = data is Map && data['data'] is List
            ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _switchAccount() async {
    final auth = context.read<AuthStore>();
    final selected = await showModalBottomSheet<int>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.all(16),
              child: Text(UiText.t(context, 'Pilih akun'),
                  style: const TextStyle(
                      fontSize: 18, fontWeight: FontWeight.w700)),
            ),
            for (final account in auth.accounts)
              ListTile(
                leading: AccountTypeAvatar(
                  account: account,
                  radius: 20,
                  token: auth.api.accessToken,
                  showBadge: true,
                ),
                title: Text('${account['display_name'] ?? ''}'),
                subtitle: Text('@${account['handle'] ?? ''}'),
                trailing: account['account_id'] == auth.activeAccountId
                    ? const Icon(Icons.check)
                    : null,
                onTap: () => Navigator.of(context).pop(account['account_id']),
              ),
            const SizedBox(height: 10),
          ],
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
                    padding: const EdgeInsets.fromLTRB(10, 10, 10, 8),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            GestureDetector(
                              onTap: () => _openProfilePhoto(account, token),
                              child: AccountTypeAvatar(
                                account: account,
                                radius: 26,
                                token: token,
                                showBadge: true,
                                backgroundColor:
                                    typeColor(type).withValues(alpha: 0.15),
                                foregroundColor: typeColor(type),
                              ),
                            ),
                            const SizedBox(width: 12),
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
                        const SizedBox(height: 8),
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
                                    fontSize: 16,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                              ),
                              if (account?['verified'] == true) ...[
                                const SizedBox(width: 4),
                                const Icon(
                                  Icons.verified,
                                  size: 15,
                                  color: Color(0xFF16A34A),
                                ),
                              ],
                            ],
                          ),
                        ),
                        const SizedBox(height: 1),
                        Semantics(
                          container: true,
                          child: Row(
                            children: [
                              Text(
                                '@${account?['handle'] ?? ''}',
                                style: TextStyle(
                                  fontSize: 12.5,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                              ),
                              if (type != null && type != 'personal') ...[
                                Text(
                                  ' · ',
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                                ),
                                Icon(
                                  typeIcon(type),
                                  size: 13,
                                  color: Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                                ),
                                const SizedBox(width: 3),
                                Flexible(
                                  child: Text(
                                    businessTypeName(context, type),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 12.5,
                                      color: Theme.of(context)
                                          .colorScheme
                                          .onSurfaceVariant,
                                    ),
                                  ),
                                ),
                              ],
                            ],
                          ),
                        ),
                        if ('${account?['bio'] ?? ''}'.trim().isNotEmpty) ...[
                          const SizedBox(height: 6),
                          Semantics(
                            container: true,
                            child: ExpandableBio('${account?['bio']}'),
                          ),
                        ],
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            ConstrainedBox(
                              constraints: const BoxConstraints(minHeight: 46),
                              child: ActionChip(
                                visualDensity: VisualDensity.compact,
                                materialTapTargetSize:
                                    MaterialTapTargetSize.padded,
                                avatar: const Icon(Icons.add, size: 16),
                                label: Text(
                                  UiText.t(context, 'Buat post'),
                                  style: const TextStyle(fontSize: 12),
                                ),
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
                              ),
                            ),
                            if (auth.accounts.length > 1)
                              ConstrainedBox(
                                constraints:
                                    const BoxConstraints(minHeight: 46),
                                child: ActionChip(
                                  visualDensity: VisualDensity.compact,
                                  materialTapTargetSize:
                                      MaterialTapTargetSize.padded,
                                  avatar: const Icon(
                                    Icons.switch_account_outlined,
                                    size: 16,
                                  ),
                                  label: Text(
                                    otherBusiness
                                        ? UiText.t(context, 'Ganti ke bisnis')
                                        : UiText.t(context, 'Ganti akun'),
                                    style: const TextStyle(fontSize: 12),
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
                      const SizedBox(height: 6),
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
                                  borderRadius: BorderRadius.circular(6),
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
                                                const TextStyle(fontSize: 10),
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
              ],
            ),
          );
        },
      ),
    );
  }
}
