import 'dart:math' as math;

import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart';
import '../widgets/fluent/app_menu.dart';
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
import '../widgets/type_glyph.dart';
import '../widgets/photo_viewer.dart';
import '../widgets/profile_stats.dart';
import 'business_location_screen.dart';
import 'edit_profile_screen.dart';
import 'follow_list_screen.dart';
import '../auth/qr_scan_screen.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';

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
    final selected = await showAppSheet<int>(
      context: context,
      isScrollControlled: true,
      maxWidth: 620,
      builder: (sheetContext) {
        final theme = FluentTheme.of(sheetContext);
        final accent = theme.accentColor.normal;
        final muted = theme.resources.textFillColorSecondary;
        final cardColor = Color.alphaBlend(
          theme.cardColor,
          theme.resources.solidBackgroundFillColorBase,
        );
        final borderColor = theme.resources.dividerStrokeColorDefault;
        final media = MediaQuery.sizeOf(sheetContext);
        final landscape = media.width > media.height;
        final activeId = auth.activeAccountId;

        return SafeArea(
          top: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxHeight: media.height * (landscape ? 0.8 : 0.62),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 4),
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: borderColor,
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 6),
                  child: Row(
                    children: [
                      Icon(FluentIcons.people, size: 17, color: accent),
                      const SizedBox(width: 7),
                      Expanded(
                        child: Text(
                          UiText.t(sheetContext, 'Pilih akun'),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                Flexible(
                  child: LayoutBuilder(
                    builder: (context, constraints) {
                      final columns = constraints.maxWidth >= 520 ? 2 : 1;
                      return GridView.builder(
                        shrinkWrap: true,
                        padding: const EdgeInsets.fromLTRB(12, 2, 12, 10),
                        gridDelegate:
                            SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: columns,
                          mainAxisExtent: 56,
                          mainAxisSpacing: 6,
                          crossAxisSpacing: 6,
                        ),
                        itemCount: auth.accounts.length,
                        itemBuilder: (context, index) {
                          final account = auth.accounts[index];
                          final id = account['account_id'];
                          final current = id == activeId;
                          final name = '${account['display_name'] ?? ''}';
                          final handle = '${account['handle'] ?? ''}';
                          final typeCode =
                              '${account['type_code'] ?? 'personal'}';
                          final typeLabel = typeCode == 'personal'
                              ? UiText.t(sheetContext, 'Personal')
                              : businessTypeName(
                                  sheetContext, typeCode, typeCode);
                          final label = '$name, @$handle, $typeLabel';
                          return Semantics(
                            button: true,
                            selected: current,
                            label: label,
                            excludeSemantics: true,
                            onTap: () =>
                                Navigator.of(sheetContext).pop(id),
                            child: Button(
                              onPressed: () =>
                                  Navigator.of(sheetContext).pop(id),
                              style: ButtonStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.zero,
                                ),
                                backgroundColor: WidgetStatePropertyAll(
                                  current
                                      ? accent.withValues(alpha: 0.10)
                                      : cardColor,
                                ),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                    side: BorderSide(
                                      color: current
                                          ? accent.withValues(alpha: 0.45)
                                          : borderColor,
                                    ),
                                  ),
                                ),
                              ),
                              child: Padding(
                                padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
                                child: Row(
                                  children: [
                                    AccountTypeAvatar(
                                      account: account,
                                      radius: 17,
                                      token: auth.api.accessToken,
                                      showBadge: true,
                                    ),
                                    const SizedBox(width: 9),
                                    Expanded(
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            name,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              fontSize: 13,
                                              fontWeight: FontWeight.w700,
                                            ),
                                          ),
                                          Text(
                                            '@$handle · $typeLabel',
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: muted,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    if (current) ...[
                                      const SizedBox(width: 4),
                                      Icon(
                                        FluentIcons.check_mark,
                                        size: 18,
                                        color: accent,
                                      ),
                                    ],
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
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

  int _columnsFor(double width) {
    if (width >= 760) return 5;
    if (width >= 430) return 4;
    if (width >= 300) return 3;
    return 2;
  }

  Future<void> _copyHandle(Map<String, dynamic>? account) async {
    final handle = '${account?['handle'] ?? ''}'.trim();
    if (handle.isEmpty) return;
    await Clipboard.setData(ClipboardData(text: '@$handle'));
    if (!mounted) return;
    showAppToast(context, UiText.t(context, 'Username disalin.'));
  }

  Future<void> _openCreatePost() async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => const CreatePostScreen()),
    );
    if (!mounted) return;
    final auth = context.read<AuthStore>();
    await auth.refresh();
    if (mounted) await _load(auth.activeAccount?['account_id'] as int?);
  }

  void _openFollowList(int tab) {
    final auth = context.read<AuthStore>();
    final account = auth.activeAccount;
    final activeId = account?['account_id'] as int?;
    if (activeId == null) return;
    Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => FollowListScreen(
          accountId: activeId,
          initialTab: tab,
          accountName: accountName(account),
          followersCount:
              (account?['followers_count'] as num?)?.toInt() ?? 0,
          followingCount:
              (account?['following_count'] as num?)?.toInt() ?? 0,
        ),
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
    final fill = FluentTheme.of(context).resources.controlFillColorSecondary;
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
                  decoration: BoxDecoration(color: fill, shape: BoxShape.circle),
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
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                Container(
                  width: 120,
                  height: 44,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                Container(
                  width: 140,
                  height: 44,
                  decoration: BoxDecoration(
                    color: fill,
                    borderRadius: BorderRadius.circular(8),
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

  Widget _businessInfo(
    BuildContext context,
    Map<String, dynamic>? account,
    String? type,
  ) {
    if (type == null || type == 'personal' || type.isEmpty) {
      return const SizedBox.shrink();
    }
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
              '$weekdayLabel · ${UiText.t(context, 'Tutup')}'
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

  Widget _profileCard(
    BuildContext context,
    AuthStore auth,
    Map<String, dynamic>? account,
    String? type,
    String? token,
  ) {
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    final accent = theme.accentColor.normal;
    final showType = type != null && type != 'personal';
    final typeLabel = businessTypeName(
      context,
      type ?? '',
      '${account?['type_label'] ?? ''}',
    );
    final typeColorValue = typeColor(context, type);
    final handle = '${account?['handle'] ?? ''}'.trim();
    final activeId = auth.activeAccount?['account_id'] as int?;
    final otherBusiness = auth.accounts.any(
      (item) =>
          item['account_id'] != activeId &&
          '${item['type_code']}' != 'personal' &&
          item['is_active'] == true,
    );

    final avatarBase = AccountTypeAvatar(
      account: account,
      radius: 26,
      token: token,
      showBadge: true,
      backgroundColor: typeColorValue.withValues(alpha: 0.15),
      foregroundColor: typeColorValue,
    );
    final avatarWidget = _live != null
        ? LiveProfileRing(
            onTap: _openOwnLive,
            label: UiText.t(context, 'Sedang live'),
            size: 66,
            child: avatarBase,
          )
        : avatarBase;

    return Card(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            LayoutBuilder(
              builder: (context, constraints) {
                final compact = constraints.maxWidth < 280;
                final stats = ProfileStats(
                  posts: _posts.length,
                  followers:
                      (account?['followers_count'] as num?)?.toInt() ?? 0,
                  following:
                      (account?['following_count'] as num?)?.toInt() ?? 0,
                  onFollowersTap: activeId == null
                      ? null
                      : () => _openFollowList(0),
                  onFollowingTap: activeId == null
                      ? null
                      : () => _openFollowList(1),
                );
                final avatar = GestureDetector(
                  onTap: _live != null
                      ? _openOwnLive
                      : () => _openProfilePhoto(account, token),
                  child: avatarWidget,
                );
                final nameRow = Semantics(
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
                );
                final handleRow = Row(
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
                );
                if (compact) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Row(
                        children: [
                          avatar,
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                nameRow,
                                const SizedBox(height: 1),
                                handleRow,
                              ],
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      stats,
                    ],
                  );
                }
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.center,
                      children: [
                        avatar,
                        const SizedBox(width: 12),
                        Expanded(child: stats),
                      ],
                    ),
                    const SizedBox(height: 8),
                    nameRow,
                    const SizedBox(height: 1),
                    handleRow,
                  ],
                );
              },
            ),
            if (_live != null) ...[
              const SizedBox(height: 6),
              Semantics(
                button: true,
                label: UiText.t(context, 'Kelola live'),
                child: ExcludeSemantics(
                  child: Tooltip(
                    message: UiText.t(context, 'Kelola live'),
                    child: HoverButton(
                      onPressed: _openOwnLive,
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
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                SizedBox(
                  height: 38,
                  child: FilledButton(
                    onPressed: _openCreatePost,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 10),
                      ),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(8),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.add, size: 14),
                        const SizedBox(width: 5),
                        Text(
                          UiText.t(context, 'Buat post'),
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                if (auth.accounts.length > 1)
                  SizedBox(
                    height: 38,
                    child: Button(
                      onPressed: _switchAccount,
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll(
                          EdgeInsets.symmetric(horizontal: 10),
                        ),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(FluentIcons.switch_user, size: 14),
                          const SizedBox(width: 5),
                          Text(
                            otherBusiness
                                ? UiText.t(context, 'Ganti ke bisnis')
                                : UiText.t(context, 'Ganti akun'),
                            style: const TextStyle(
                              fontSize: 12.5,
                              fontWeight: FontWeight.w600,
                            ),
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
    );
  }

  Widget _emptyPosts(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 32),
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
            UiText.t(context, 'Post yang Anda buat akan tampil di sini.'),
            textAlign: TextAlign.center,
            style: TextStyle(
              fontSize: 12,
              height: 1.3,
              color: theme.resources.textFillColorSecondary,
            ),
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: FilledButton(
              onPressed: _openCreatePost,
              style: ButtonStyle(
                padding: const WidgetStatePropertyAll(
                  EdgeInsets.symmetric(horizontal: 12),
                ),
                shape: WidgetStatePropertyAll(
                  RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.add, size: 14),
                  const SizedBox(width: 5),
                  Text(
                    UiText.t(context, 'Buat post'),
                    style: const TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _postTile(
    BuildContext context,
    Map<String, dynamic> post,
    String? token,
  ) {
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    final media = post['media'];
    final first = media is List && media.isNotEmpty ? media.first : null;
    final caption = '${post['caption'] ?? ''}'.trim();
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

  Widget _postsPane(
    BuildContext context,
    int columns,
    String? token, {
    required bool scrollable,
  }) {
    if (_loading) {
      return scrollable
          ? const Center(child: ProgressRing())
          : const Padding(
              padding: EdgeInsets.all(32),
              child: Center(child: ProgressRing()),
            );
    }
    if (_posts.isEmpty) {
      final empty = _emptyPosts(context);
      return scrollable
          ? Center(child: SingleChildScrollView(child: empty))
          : empty;
    }
    if (scrollable) {
      return CustomScrollView(
        physics: const ClampingScrollPhysics(),
        slivers: [
          SliverGrid(
            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
              crossAxisCount: columns,
              crossAxisSpacing: 6,
              mainAxisSpacing: 6,
            ),
            delegate: SliverChildBuilderDelegate(
              (context, index) => _postTile(context, _posts[index], token),
              childCount: _posts.length,
            ),
          ),
          if (widget.active)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.only(top: 6),
                child: AdBannerSlot(active: widget.active),
              ),
            ),
          const SliverToBoxAdapter(child: SizedBox(height: 8)),
        ],
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        GridView.builder(
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          padding: EdgeInsets.zero,
          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: columns,
            crossAxisSpacing: 6,
            mainAxisSpacing: 6,
          ),
          itemCount: _posts.length,
          itemBuilder: (context, index) =>
              _postTile(context, _posts[index], token),
        ),
        if (widget.active) AdBannerSlot(active: widget.active),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final account = auth.activeAccount;
    final type = account?['type_code'] as String?;
    final token = auth.api.accessToken;
    final theme = FluentTheme.of(context);
    final handle = '${account?['handle'] ?? ''}'.trim();
    final headerSubtitle = handle.isNotEmpty
        ? '@$handle'
        : accountName(account);
    final unread = auth.unreadNotifications;
    final unreadLabel = unread > 9 ? '9+' : '$unread';
    final danger = context.sekitar.danger;
    return AppScaffold(
      appBar: AppBar(
        title: Row(
          children: [
            AccountTypeAvatar(
              account: account,
              radius: 15,
              token: token,
              showBadge: false,
              showStatusDot: true,
            ),
            const SizedBox(width: 9),
            Expanded(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    AppLocalizations.of(context).profileTitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 16.5,
                      fontWeight: FontWeight.w600,
                      height: 1.15,
                    ),
                  ),
                  Text(
                    headerSubtitle,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      height: 1.2,
                      color: theme.resources.textFillColorSecondary,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
        actions: [
          SizedBox(
            width: 38,
            height: 38,
            child: Stack(
              clipBehavior: Clip.none,
              children: [
                Positioned.fill(
                  child: Padding(
                    padding: const EdgeInsetsDirectional.only(top: 4, end: 4),
                    child: Tooltip(
                      message: unread > 0
                          ? '${UiText.t(context, 'Notifikasi')} ($unreadLabel)'
                          : UiText.t(context, 'Notifikasi'),
                      child: IconButton(
                        iconButtonMode: IconButtonMode.small,
                        style: const ButtonStyle(
                          padding: WidgetStatePropertyAll(EdgeInsets.zero),
                        ),
                        icon: const Icon(FluentIcons.ringer, size: 18),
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
                  ),
                ),
                if (unread > 0)
                  PositionedDirectional(
                    top: 0,
                    end: -2,
                    child: IgnorePointer(
                      child: Container(
                        constraints: const BoxConstraints(
                          minWidth: 17,
                          minHeight: 14,
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 4,
                          vertical: 1,
                        ),
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: danger,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: theme.micaBackgroundColor,
                            width: 1.2,
                          ),
                        ),
                        child: Text(
                          unreadLabel,
                          style: TextStyle(
                            color: danger.basedOnLuminance(),
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            height: 1.0,
                          ),
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 4),
          _ProfileMenuButton(
            tooltip: UiText.t(context, 'Menu profil'),
            entries: [
              _ProfileMenuEntry(
                value: 'history',
                icon: FluentIcons.history,
                label: UiText.t(context, 'Riwayat order'),
              ),
              _ProfileMenuEntry(
                value: 'saved',
                icon: FluentIcons.single_bookmark,
                label: UiText.t(context, 'Post disimpan'),
              ),
              _ProfileMenuEntry(
                value: 'channels',
                icon: FluentIcons.megaphone,
                label: UiText.t(context, 'Saluran'),
              ),
              _ProfileMenuEntry(
                value: 'referral',
                icon: FluentIcons.gift_card,
                label: UiText.t(context, 'Undang teman'),
              ),
              _ProfileMenuEntry(
                value: 'affiliate',
                icon: FluentIcons.megaphone,
                label: UiText.t(context, 'Program affiliate'),
              ),
              _ProfileMenuEntry(
                value: 'events',
                icon: FluentIcons.event,
                label: UiText.t(context, 'Event sekitar'),
              ),
              if (!isDesktopClient)
                _ProfileMenuEntry(
                  value: 'qrlogin',
                  icon: FluentIcons.generic_scan,
                  label: UiText.t(context, 'Pindai QR Login'),
                ),
              _ProfileMenuEntry(
                value: 'switch',
                icon: FluentIcons.switch_user,
                label: UiText.t(context, 'Ganti akun'),
              ),
              if (type == 'personal')
                _ProfileMenuEntry(
                  value: 'edit',
                  icon: FluentIcons.edit,
                  label: UiText.t(context, 'Edit profil'),
                ),
              if (type != 'personal')
                _ProfileMenuEntry(
                  value: 'business',
                  icon: FluentIcons.shop,
                  label: UiText.t(context, 'Pengaturan usaha'),
                ),
              _ProfileMenuEntry(
                value: 'settings',
                icon: FluentIcons.settings,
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
                            iconButtonMode: IconButtonMode.small,
                            icon: const Icon(FluentIcons.back),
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
          const SizedBox(width: 8),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 480;
          final maxContent = isWide ? 1180.0 : 980.0;
          final contentWidth = math.min(constraints.maxWidth, maxContent);
          final side = (constraints.maxWidth - contentWidth) / 2;
          final innerWidth = math.max(0.0, contentWidth - 24);
          final sidebarWidth = isWide
              ? (innerWidth * 0.42).clamp(200.0, 280.0)
              : innerWidth;
          final postsWidth = isWide
              ? math.max(0.0, innerWidth - sidebarWidth - 14)
              : innerWidth;
          final columns = _columnsFor(postsWidth);
          final profileWidget = account == null
              ? _profileSkeleton(context)
              : _profileCard(context, auth, account, type, token);
          final postsWidget = _loading
              ? _postsSkeleton(context, columns)
              : _postsPane(context, columns, token, scrollable: isWide);
          return _Refreshable(
            onRefresh: () async {
              await auth.refresh();
              await _load(auth.activeAccount?['account_id'] as int?);
            },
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
          style: const ButtonStyle(
            padding: WidgetStatePropertyAll(EdgeInsets.zero),
          ),
          icon: const Icon(FluentIcons.more_vertical, size: 18),
          onPressed: () => _controller.showFlyout<void>(
            placementMode: FlyoutPlacementMode.bottomRight,
            builder: (context) => appMenuFlyout(
              items: [
                for (final entry in widget.entries)
                  MenuFlyoutItem(
                    leading: Icon(entry.icon, size: 16),
                    text: Text(entry.label),
                    onPressed: () {
                      _controller.forceClose();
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
