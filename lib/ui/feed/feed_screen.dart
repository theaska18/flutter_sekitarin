import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
import 'package:flutter/services.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/live_host_service.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../../state/last_location.dart';
import '../common.dart';
import '../widgets/ad_banner_slot.dart';
import '../widgets/floating_filter_bar.dart';
import '../chat/chat_room_screen.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/photo_viewer.dart';
import 'comments_sheet.dart';
import 'create_post_screen.dart';
import 'reels_screen.dart';
import 'post_detail_screen.dart';
import 'stories_bar.dart';
import '../widgets/reel_filter.dart';
import '../widgets/video_attachment.dart';
import '../live/live_host_screen.dart';
import '../live/live_viewer_screen.dart';
import '../live/live_widgets.dart';
import '../contacts/contacts_screen.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../theme.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key, this.active = true});

  final bool active;

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final GlobalKey _filterKey = GlobalKey();
  final ScrollController _scroll = ScrollController();
  double _filterHeight = 44;
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  String? _error;
  bool _hasMore = false;
  bool _loadingMore = false;
  bool _loadMoreFailed = false;
  int _loadSeq = 0;
  final ValueNotifier<bool> _filterElevated = ValueNotifier(false);
  String _scopeFilter = 'all';
  final Set<int> _savedIds = {};
  final Set<int> _hiddenIds = {};
  List<Map<String, dynamic>> _newPosts = [];
  List<Map<String, dynamic>> _lives = [];
  bool _livesLoading = true;
  double? _liveLat;
  double? _liveLng;
  Timer? _refreshTimer;

  @override
  void initState() {
    super.initState();
    if (widget.active) {
      _load();
    } else {
      _loading = false;
    }
    _loadPrefs();
    _scroll.addListener(_onScroll);
    _refreshTimer = Timer.periodic(const Duration(seconds: 60), (_) {
      if (!mounted || !widget.active || _newPosts.isNotEmpty) return;
      if (WidgetsBinding.instance.lifecycleState != AppLifecycleState.resumed) {
        return;
      }
      _load(silent: true);
    });
  }

  @override
  void didUpdateWidget(covariant FeedScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.active && !oldWidget.active) {
      if (_posts.isEmpty) {
        _load();
      } else {
        _load(silent: true);
      }
    }
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() {
      _savedIds
        ..clear()
        ..addAll(
          (prefs.getStringList('saved_posts') ?? const <String>[])
              .map(int.tryParse)
              .whereType<int>(),
        );
      _hiddenIds
        ..clear()
        ..addAll(
          (prefs.getStringList('hidden_posts') ?? const <String>[])
              .map(int.tryParse)
              .whereType<int>(),
        );
    });
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final pixels = _scroll.position.pixels;
    final elevated = pixels > 4;
    if (elevated != _filterElevated.value) {
      _filterElevated.value = elevated;
    }
    if (_hasMore &&
        !_loadingMore &&
        !_loadMoreFailed &&
        _scroll.position.maxScrollExtent > 0 &&
        _scroll.position.pixels >= _scroll.position.maxScrollExtent - 400) {
      _loadMore();
    }
  }

  @override
  void dispose() {
    _refreshTimer?.cancel();
    _scroll.dispose();
    _filterElevated.dispose();
    super.dispose();
  }

  Future<void> _loadLives({double? lat, double? lng}) async {
    if (!mounted) return;
    if (lat != null && lng != null) {
      _liveLat = lat;
      _liveLng = lng;
    }
    final useLat = _liveLat ?? LastLocation.cached?.latitude;
    final useLng = _liveLng ?? LastLocation.cached?.longitude;
    try {
      final query = <String, String>{};
      if (useLat != null && useLng != null) {
        query['lat'] = '$useLat';
        query['lng'] = '$useLng';
      }
      final data = await context.read<AuthStore>().api.get(
        'live',
        query: query,
      );
      if (!mounted) return;
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .where((item) => item['is_host'] != true)
                .toList()
          : <Map<String, dynamic>>[];
      setState(() {
        _lives = rows;
        _livesLoading = false;
      });
    } catch (_) {
      // The live tray is optional; keep the existing list on failure.
      if (mounted) setState(() => _livesLoading = false);
    }
  }

  Future<void> _startLiveFromFeed() async {
    final auth = context.read<AuthStore>();
    final account = auth.activeAccount;
    if (account == null) return;
    if (LiveHostService.instance.isActive) {
      await Navigator.of(context).push<bool>(
        FluentPageRoute<bool>(
          settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
          builder: (_) => LiveHostScreen(
            account: LiveHostService.instance.account ?? account,
            resumeSession: true,
          ),
        ),
      );
    } else {
      await Navigator.of(context).push<bool>(
        FluentPageRoute<bool>(
          settings: const RouteSettings(name: LiveHostRouteTracker.routeName),
          builder: (_) => LiveHostScreen(account: account),
        ),
      );
    }
    if (mounted) _loadLives();
  }

  Future<void> _openLiveFromTray(Map<String, dynamic> live) async {
    final id = live['live_id'];
    if (id is! int) return;
    await Navigator.of(context).push<void>(
      FluentPageRoute<void>(
        builder: (_) => LiveViewerScreen(liveId: id, initialLive: live),
      ),
    );
    if (mounted) _loadLives();
  }

  Widget _liveRing({
    required Widget child,
    bool live = true,
    bool highlight = false,
    double size = 52,
  }) {
    final scheme = _tone(context);
    final decoration = highlight
        ? BoxDecoration(
            shape: BoxShape.circle,
            gradient: LinearGradient(
              colors: [scheme.primary, context.sekitar.accent],
            ),
          )
        : BoxDecoration(
            shape: BoxShape.circle,
            gradient: live
                ? LinearGradient(
                    begin: Alignment.topLeft,
                    end: Alignment.bottomRight,
                    colors: [
                      context.sekitar.accent,
                      context.sekitar.warningBright,
                    ],
                  )
                : null,
            color: live ? null : scheme.outlineVariant,
          );
    return Container(
      width: size,
      height: size,
      padding: const EdgeInsets.all(2.5),
      decoration: decoration,
      child: Container(
        padding: EdgeInsets.all(highlight ? 0 : 2),
        decoration: BoxDecoration(
          shape: BoxShape.circle,
          color: highlight ? Colors.transparent : scheme.surface,
        ),
        child: ClipOval(child: child),
      ),
    );
  }

  Widget _liveTrayAvatar(Map<String, dynamic> live) {
    final token = context.read<AuthStore>().api.accessToken;
    final headers = token == null
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    final host = live['host'] is Map
        ? Map<String, dynamic>.from(live['host'] as Map)
        : <String, dynamic>{};
    int? imageId;
    if (live['cover_media_id'] is int && (live['cover_media_id'] as int) > 0) {
      imageId = live['cover_media_id'] as int;
    } else if (host['avatar_media_id'] is int &&
        (host['avatar_media_id'] as int) > 0) {
      imageId = host['avatar_media_id'] as int;
    }
    if (imageId == null) {
      return Container(
        color: _tone(context).primaryContainer,
        alignment: Alignment.center,
        child: Icon(FluentIcons.shop, size: 22, color: _tone(context).primary),
      );
    }
    return AppNetworkImage(
      url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
      headers: headers,
      fit: BoxFit.cover,
      lowQuality: true,
      thumbnailWidth: 120,
    );
  }

  Widget _liveStrip(BuildContext context, {bool compact = false}) {
    final scheme = _tone(context);
    if (_lives.isEmpty && !_livesLoading) {
      return SizedBox(
        height: 36,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
              compact ? 4 : 12, 0, compact ? 4 : 12, 0),
          child: Row(
            children: [
              Semantics(
                button: true,
                label: UiText.t(context, 'Mulai Live'),
                excludeSemantics: true,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _startLiveFromFeed,
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 10),
                    decoration: BoxDecoration(
                      color: scheme.primary,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          FluentIcons.video,
                          size: 16,
                          color: scheme.onPrimary,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          UiText.t(context, 'Mulai Live'),
                          style: TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (!compact) ...[
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    UiText.t(context, 'Belum ada live'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 11.5,
                      color: scheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }
    final itemCount = 1 + (_livesLoading && _lives.isEmpty ? 2 : _lives.length);
    return SizedBox(
      height: 64,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
        itemCount: itemCount,
        separatorBuilder: (_, __) => const SizedBox(width: 8),
        itemBuilder: (context, index) {
          if (index == 0) {
            return SizedBox(
              width: 56,
              child: Semantics(
                container: true,
                button: true,
                label: UiText.t(context, 'Mulai Live'),
                excludeSemantics: true,
                onTap: _startLiveFromFeed,
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: _startLiveFromFeed,
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _liveRing(
                        highlight: true,
                        live: false,
                        size: 46,
                        child: Container(
                          color: scheme.primary,
                          alignment: Alignment.center,
                          child: Icon(
                            FluentIcons.video,
                            size: 22,
                            color: scheme.onPrimary,
                          ),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        UiText.t(context, 'Mulai Live'),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }
          if (_lives.isEmpty) {
            return SizedBox(
              width: 56,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Container(
                    width: 46,
                    height: 46,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      color: scheme.surfaceContainerHighest,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Container(
                    width: 44,
                    height: 9,
                    decoration: BoxDecoration(
                      color: scheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ],
              ),
            );
          }
          final live = _lives[index - 1];
          final host = live['host'] is Map
              ? Map<String, dynamic>.from(live['host'] as Map)
              : <String, dynamic>{};
          final hostName = '${host['display_name'] ?? ''}';
          final title = '${live['title'] ?? ''}'.trim();
          final semanticParts = <String>[
            if (hostName.isNotEmpty) hostName,
            if (title.isNotEmpty) title,
          ].join(' · ');
          return SizedBox(
            width: 56,
            child: Tooltip(
              message: title.isEmpty ? hostName : title,
              excludeFromSemantics: true,
              style: const TooltipThemeData(
                waitDuration: Duration(milliseconds: 500),
              ),
              child: Semantics(
                container: true,
                button: true,
                label: semanticParts.isEmpty
                    ? UiText.t(context, 'Live sekarang')
                    : '${UiText.t(context, 'Live sekarang')}: $semanticParts',
                excludeSemantics: true,
                onTap: () => _openLiveFromTray(live),
                child: GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _openLiveFromTray(live),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Stack(
                        clipBehavior: Clip.none,
                        alignment: Alignment.bottomCenter,
                        children: [
                          _liveRing(size: 46, child: _liveTrayAvatar(live)),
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
                      const SizedBox(height: 3),
                      Text(
                        hostName.isNotEmpty ? hostName : title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        textAlign: TextAlign.center,
                        style: const TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Future<void> _load({bool silent = false}) async {
    if (!silent) {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    final seq = ++_loadSeq;
    final auth = context.read<AuthStore>();
    final api = auth.api;
    try {
      // Default "Semua" feed loads immediately with the cached position (if
      // any); only the nearby filter waits briefly for a quick GPS fix.
      var position = LastLocation.cached;
      if (position == null && _scopeFilter != 'all') {
        final reading = await LocationService.quick();
        position = reading?.point;
      }
      unawaited(_loadLives(lat: position?.latitude, lng: position?.longitude));
      final query = <String, String>{'limit': '20'};
      if (_scopeFilter != 'all') {
        query['scope'] = _scopeFilter;
      }
      if (position != null) {
        query['lat'] = '${position.latitude}';
        query['lng'] = '${position.longitude}';
        query['radius'] = '2000';
      }
      final data = await api.get('feed', query: query);
      if (!mounted || seq != _loadSeq) return;
      final fetched = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];
      final hasMore = data is Map && data['has_more'] == true;
      if (silent && _posts.isNotEmpty) {
        final known = _posts.map((item) => item['post_id']).toSet();
        final fresh = fetched
            .where((item) => !known.contains(item['post_id']))
            .toList();
        if (fresh.isNotEmpty) {
          setState(() => _newPosts = fresh);
        }
        return;
      }
      setState(() {
        _posts = fetched;
        _newPosts = [];
        _error = null;
        _hasMore = hasMore;
        _loadMoreFailed = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      final message = apiErrorMessage(context, error);
      setState(() {
        _loading = false;
        if (_posts.isEmpty) {
          _error = message;
        }
      });
      if (!silent && _posts.isNotEmpty) showErrorSnack(context, error);
    } finally {
      if (mounted && seq == _loadSeq && _loading) {
        setState(() => _loading = false);
      }
    }
  }

  void _setScope(String value) {
    if (_scopeFilter == value) return;
    setState(() {
      _scopeFilter = value;
      _newPosts = [];
      _loadMoreFailed = false;
    });
    _load();
  }

  Future<void> _loadMore() async {
    if (_loadingMore || !_hasMore || _posts.isEmpty) return;
    final seq = _loadSeq;
    setState(() {
      _loadingMore = true;
      _loadMoreFailed = false;
    });
    try {
      // Pagination uses the cached position so scrolling never waits for GPS.
      final cached = LastLocation.cached;
      final query = <String, String>{
        'limit': '20',
        'before_id': '${_posts.last['post_id']}',
      };
      if (_scopeFilter != 'all') {
        query['scope'] = _scopeFilter;
      }
      if (cached != null) {
        query['lat'] = '${cached.latitude}';
        query['lng'] = '${cached.longitude}';
        query['radius'] = '2000';
      }
      final data = await context.read<AuthStore>().api.get(
        'feed',
        query: query,
      );
      if (!mounted || seq != _loadSeq) return;
      final fetched = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
          : <Map<String, dynamic>>[];
      final known = _posts.map((item) => item['post_id']).toSet();
      final fresh = fetched
          .where((item) => !known.contains(item['post_id']))
          .toList();
      setState(() {
        _posts.addAll(fresh);
        _hasMore = data is Map && data['has_more'] == true && fresh.isNotEmpty;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted || seq != _loadSeq) return;
      setState(() {
        _loadingMore = false;
        _loadMoreFailed = true;
      });
      showErrorSnack(context, error);
    }
  }

  void _showNewPosts() {
    if (_newPosts.isEmpty) return;
    setState(() {
      _posts = [..._newPosts, ..._posts];
      _newPosts = [];
    });
    if (_scroll.hasClients) {
      _scroll.animateTo(
        0,
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOut,
      );
    }
  }

  Future<void> _toggleSaved(Map<String, dynamic> post) async {
    final id = post['post_id'] as int;
    final prefs = await SharedPreferences.getInstance();
    final saved = {...(prefs.getStringList('saved_posts') ?? const <String>[])};
    final isSaved = _savedIds.contains(id);
    if (isSaved) {
      saved.remove('$id');
    } else {
      saved.add('$id');
    }
    await prefs.setStringList('saved_posts', saved.toList());
    if (!mounted) return;
    setState(() {
      if (isSaved) {
        _savedIds.remove(id);
      } else {
        _savedIds.add(id);
      }
    });
  }

  String _postLink(Map<String, dynamic> post) =>
      'https://byderr.com/post/${post['post_id']}';

  Future<void> _sharePost(Map<String, dynamic> post) async {
    final account = post['account'] is Map
        ? Map<String, dynamic>.from(post['account'] as Map)
        : <String, dynamic>{};
    final caption = '${post['caption'] ?? ''}'.trim();
    final handle = '${account['handle'] ?? ''}';
    await Share.share(
      [
        if (caption.isNotEmpty) caption,
        if (handle.isNotEmpty) '@$handle',
        _postLink(post),
      ].join('\n'),
    );
  }

  Future<void> _copyLink(Map<String, dynamic> post) async {
    await Clipboard.setData(ClipboardData(text: _postLink(post)));
    if (!mounted) return;
    showAppToast(context, UiText.t(context, 'Tautan disalin.'));
  }

  Future<void> _hidePost(Map<String, dynamic> post) async {
    final id = post['post_id'] as int;
    final prefs = await SharedPreferences.getInstance();
    final hidden = {
      ...(prefs.getStringList('hidden_posts') ?? const <String>[]),
    };
    hidden.add('$id');
    await prefs.setStringList('hidden_posts', hidden.toList());
    if (!mounted) return;
    setState(() => _hiddenIds.add(id));
  }

  Future<void> _reportPost(Map<String, dynamic> post) async {
    final reason = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Laporkan post')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final entry in <String, String>{
              'spam': UiText.t(dialogContext, 'Spam'),
              'abuse': UiText.t(dialogContext, 'Pelecehan'),
              'fraud': UiText.t(dialogContext, 'Penipuan'),
              'inappropriate': UiText.t(dialogContext, 'Tidak pantas'),
              'other': UiText.t(dialogContext, 'Lainnya'),
            }.entries)
              ListTile(
                margin: EdgeInsets.zero,
                shape: const RoundedRectangleBorder(),
                title: Text(entry.value),
                onPressed: () => Navigator.of(dialogContext).pop(entry.key),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
        'posts/${post['post_id']}/report',
        {'category': reason},
      );
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Laporan terkirim.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final liked = post['liked'] == true;
    final previousCount = (post['like_count'] as num? ?? 0).toInt();
    final api = context.read<AuthStore>().api;
    setState(() {
      post['liked'] = !liked;
      post['like_count'] = math.max(0, previousCount + (liked ? -1 : 1));
    });
    try {
      final data = liked
          ? await api.delete('posts/${post['post_id']}/like')
          : await api.post('posts/${post['post_id']}/like');
      if (!mounted) return;
      setState(() {
        post['liked'] = data['liked'] == true;
        post['like_count'] = data['like_count'] ?? post['like_count'];
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        post['liked'] = liked;
        post['like_count'] = previousCount;
      });
      showErrorSnack(context, error);
    }
  }

  Future<void> _openComments(Map<String, dynamic> post) async {
    final landscapeSheet =
        MediaQuery.sizeOf(context).width > MediaQuery.sizeOf(context).height;
    await showAppSheet<void>(
      context: context,
      isScrollControlled: true,
      maxWidth: landscapeSheet ? 720 : 620,
      builder: (_) => CommentsSheet(post: post),
    );
    if (!mounted) return;
    await _reloadPost(post['post_id'] as int);
  }

  Future<void> _reloadPost(int postId) async {
    try {
      final data = await context.read<AuthStore>().api.get('posts/$postId');
      if (!mounted || data is! Map || data['post'] is! Map) return;
      final fresh = Map<String, dynamic>.from(data['post'] as Map);
      setState(() {
        final index = _posts.indexWhere((item) => item['post_id'] == postId);
        if (index >= 0) {
          _posts[index] = fresh;
        }
      });
    } catch (_) {
      // Keep the existing card if the refresh fails.
    }
  }

  bool _isOwnPost(Map<String, dynamic> post) {
    final account = post['account'];
    if (account is! Map) return false;
    final accountId = account['account_id'];
    return context.read<AuthStore>().accounts.any(
      (item) => item['account_id'] == accountId,
    );
  }

  Future<void> _editPost(Map<String, dynamic> post) async {
    final controller = TextEditingController(text: '${post['caption'] ?? ''}');
    final caption = await showAppDialog<String>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(UiText.t(context, 'Edit post')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              UiText.t(context, 'Caption'),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 4),
            TextBox(
              controller: controller,
              minLines: 3,
              maxLines: 6,
              maxLength: 2200,
            ),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(UiText.t(context, 'Simpan')),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();
    if (caption == null || !mounted) return;
    try {
      final data = await context.read<AuthStore>().api.patch(
        'posts/${post['post_id']}',
        {'caption': caption},
      );
      if (!mounted) return;
      if (data['post'] is Map) {
        final fresh = Map<String, dynamic>.from(data['post'] as Map);
        setState(() {
          final index = _posts.indexWhere(
            (item) => item['post_id'] == post['post_id'],
          );
          if (index >= 0) _posts[index] = fresh;
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deletePost(Map<String, dynamic> post) async {
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(UiText.t(context, 'Hapus post?')),
        content: Text(
          UiText.t(context, 'Post akan dihapus dari feed dan profil.'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(UiText.t(context, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(UiText.t(context, 'Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete('posts/${post['post_id']}');
      if (!mounted) return;
      setState(() {
        _posts.removeWhere((item) => item['post_id'] == post['post_id']);
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openDetail(Map<String, dynamic> post) async {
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
    await _reloadPost(post['post_id'] as int);
  }

  Future<void> _createPost() async {
    if (context.read<AuthStore>().activeAccount == null) {
      showErrorSnack(context, UiText.t(context, 'Pilih akun terlebih dahulu.'));
      return;
    }
    final created = await Navigator.of(
      context,
    ).push<bool>(FluentPageRoute(builder: (_) => const CreatePostScreen()));
    if (created == true && mounted) {
      if (_scopeFilter != 'all') {
        setState(() {
          _scopeFilter = 'all';
          _newPosts = [];
        });
      }
      _load();
      showAppToast(context, UiText.t(context, 'Post dibagikan.'));
    }
  }

  Future<void> _openContacts() async {
    await Navigator.of(
      context,
    ).push(FluentPageRoute<void>(builder: (_) => const ContactsScreen()));
    if (mounted) _load();
  }

  Widget _centeredState(Widget child) {
    final compact = MediaQuery.sizeOf(context).width < 700;
    final bottomPad = compact
        ? 88 + MediaQuery.viewPaddingOf(context).bottom
        : 32.0;
    return Padding(
      padding: EdgeInsets.fromLTRB(20, 8, 20, bottomPad),
      child: Center(
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          child: child,
        ),
      ),
    );
  }

  Future<void> _chatAccount(Map<String, dynamic> account) async {
    final accountId = account['account_id'];
    if (accountId is! int) return;
    try {
      final auth = context.read<AuthStore>();
      final data = await auth.api.post('conversations', {
        'type': 'direct',
        'account_id': accountId,
        if (auth.personalAccountId != null)
          'my_account_id': auth.personalAccountId,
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

  Future<void> _routeToAccount(Map<String, dynamic> account) async {
    final lat = account['lat'];
    final lng = account['lng'];
    if (lat is! num || lng is! num) return;
    final target = DirectionTarget(
      accountId: account['account_id'] as int?,
      name: '${account['display_name'] ?? ''}',
      lat: lat.toDouble(),
      lng: lng.toDouble(),
    );
    final active = DirectionService.instance.active;
    if (active != null && active.accountId != target.accountId) {
      final replace = await showAppDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [active.name, target.name],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Ya')),
            ),
          ],
        ),
      );
      if (replace != true || !mounted) return;
    }
    DirectionService.instance.start(target);
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
    );
  }

  Widget _buildPostCard(
    Map<String, dynamic> post, {
    bool fullBleed = false,
    bool grid = false,
  }) {
    final own = _isOwnPost(post);
    return _PostCard(
      post: post,
      fullBleed: fullBleed,
      grid: grid,
      own: own,
      onLike: () => _toggleLike(post),
      onComments: () => _openComments(post),
      saved: _savedIds.contains(post['post_id']),
      onSave: () => _toggleSaved(post),
      onShare: () => _sharePost(post),
      onCopyLink: () => _copyLink(post),
      onReport: own ? null : () => _reportPost(post),
      onHide: own ? null : () => _hidePost(post),
      onOpen: () => _openDetail(post),
      onChat: post['account'] is Map
          ? () =>
                _chatAccount(Map<String, dynamic>.from(post['account'] as Map))
          : null,
      onRoute: post['account'] is Map
          ? () => _routeToAccount(
              Map<String, dynamic>.from(post['account'] as Map),
            )
          : null,
      onProfile: () {
        final accountId = post['account'] is Map
            ? (post['account'] as Map)['account_id']
            : null;
        if (accountId is int) {
          openAccountProfile(
            context,
            accountId,
            initialName: (post['account'] as Map)['display_name'] as String?,
          );
        }
      },
      onEdit: own ? () => _editPost(post) : null,
      onDelete: own ? () => _deletePost(post) : null,
    );
  }

  Widget _emptyState() {
    final filterActive = _scopeFilter != 'all';
    final contactEmpty = _scopeFilter == 'contact';
    final title = contactEmpty
        ? UiText.t(context, 'Belum ada post dari kontak')
        : UiText.t(context, 'Belum ada post di sekitar');
    final subtitle = contactEmpty
        ? UiText.t(context, 'Post dari kontak Anda akan muncul di sini.')
        : UiText.t(context, 'Post dari kontak dan akun dalam radius 2 km.');
    final scheme = _tone(context);
    return _centeredState(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(
              FluentIcons.picture_library,
              size: 44,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          Text(
            title,
            textAlign: TextAlign.center,
            style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(
              subtitle,
              textAlign: TextAlign.center,
              style: const TextStyle(fontSize: 13),
            ),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: contactEmpty
                ? FilledButton(
                    onPressed: _openContacts,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.add_friend, size: 18),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Tambah kontak')),
                      ],
                    ),
                  )
                : FilledButton(
                    onPressed: _createPost,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.camera, size: 18),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Buat post')),
                      ],
                    ),
                  ),
          ),
          const SizedBox(height: 8),
          Wrap(
            alignment: WrapAlignment.center,
            spacing: 8,
            runSpacing: 6,
            children: [
              if (filterActive)
                ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 280),
                  child: OutlinedButton(
                    onPressed: () => _setScope('all'),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.filter_solid, size: 18),
                        const SizedBox(width: 6),
                        Text(UiText.t(context, 'Hapus filter')),
                      ],
                    ),
                  ),
                ),
              Button(
                onPressed: _load,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(FluentIcons.refresh, size: 16),
                    const SizedBox(width: 6),
                    Text(
                      UiText.t(context, 'Muat ulang'),
                      style: const TextStyle(fontSize: 12.5),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(
              UiText.t(
                context,
                'Post Anda dan akun yang Anda ikuti tampil di Semua; Kontak menampilkan post dari akun tersimpan.',
              ),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 11.5,
                height: 1.3,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _errorState() {
    final scheme = _tone(context);
    return _centeredState(
      Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ExcludeSemantics(
            child: Icon(
              FluentIcons.cloud,
              size: 44,
              color: scheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 300),
            child: Text(
              _error ?? UiText.global('Permintaan gagal.'),
              textAlign: TextAlign.center,
              style: TextStyle(
                fontSize: 13.5,
                height: 1.4,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
          const SizedBox(height: 14),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 280),
            child: FilledButton(
              onPressed: _load,
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(FluentIcons.refresh, size: 18),
                  const SizedBox(width: 6),
                  Text(UiText.t(context, 'Coba lagi')),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _loadMoreTile(BuildContext context) {
    if (_loadingMore) {
      return const Padding(
        padding: EdgeInsets.symmetric(vertical: 12),
        child: Center(
          child: SizedBox(
            width: 20,
            height: 20,
            child: ProgressRing(strokeWidth: 2),
          ),
        ),
      );
    }
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Center(
        child: OutlinedButton(
          onPressed: _loadMore,
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(FluentIcons.refresh, size: 16),
              const SizedBox(width: 6),
              Text(
                UiText.t(context, 'Coba lagi'),
                style: const TextStyle(fontSize: 12),
              ),
            ],
          ),
        ),
      ),
    );
  }

  List<Map<String, dynamic>> get _visiblePosts =>
      _posts.where((post) => !_hiddenIds.contains(post['post_id'])).toList();

  void _measureFilter() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final box = _filterKey.currentContext?.findRenderObject() as RenderBox?;
      if (!mounted || box == null) return;
      final height = box.size.height;
      if ((height - _filterHeight).abs() > 0.5) {
        setState(() => _filterHeight = height);
      }
    });
  }

  Widget _scopeChips(
    BuildContext context, {
    bool elevated = false,
    bool fitWidth = true,
  }) {
    return Tooltip(
      message: UiText.t(
        context,
        'Post dari kontak dan akun dalam radius 2 km.',
      ),
      excludeFromSemantics: true,
      child: FloatingFilterBar(
        items: {
          'all': UiText.t(context, 'Semua'),
          'nearby': UiText.t(context, 'Sekitar'),
          'contact': UiText.t(context, 'Kontak'),
        },
        selected: _scopeFilter,
        elevated: elevated,
        fitWidth: fitWidth,
        compact: true,
        onChanged: _setScope,
      ),
    );
  }

  Widget _iconAction(
    BuildContext context, {
    required IconData icon,
    required String tooltip,
    required VoidCallback? onPressed,
    required Color background,
    required Color foreground,
  }) {
    // Keep the header action buttons fully opaque on every background.
    final solidBackground = Color.alphaBlend(
      background,
      _tone(context).surface,
    );
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: SizedBox(
          width: 44,
          height: 44,
          child: IconButton(
            onPressed: onPressed,
            style: ButtonStyle(
              backgroundColor: WidgetStatePropertyAll(solidBackground),
              foregroundColor: WidgetStatePropertyAll(foreground),
              padding: const WidgetStatePropertyAll(EdgeInsets.zero),
              shape: WidgetStatePropertyAll(
                RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
              ),
            ),
            icon: Icon(icon, size: 20),
          ),
        ),
      ),
    );
  }

  Widget _reelsAction(BuildContext context) {
    final scheme = _tone(context);
    return _iconAction(
      context,
      icon: FluentIcons.video,
      tooltip: UiText.t(context, 'Reels'),
      onPressed: () => Navigator.of(
        context,
      ).push(FluentPageRoute<void>(builder: (_) => const ReelsScreen())),
      background: scheme.surfaceContainerHigh,
      foreground: scheme.onSurface,
    );
  }

  Widget _refreshAction(BuildContext context) {
    final scheme = _tone(context);
    return _iconAction(
      context,
      icon: FluentIcons.refresh,
      tooltip: UiText.t(context, 'Muat ulang'),
      onPressed: _load,
      background: scheme.surfaceContainerHigh,
      foreground: scheme.onSurface,
    );
  }

  Widget _createPostAction(BuildContext context) {
    final scheme = _tone(context);
    return _iconAction(
      context,
      icon: FluentIcons.edit,
      tooltip: UiText.t(context, 'Buat post'),
      onPressed: _createPost,
      background: scheme.primaryContainer,
      foreground: scheme.onPrimaryContainer,
    );
  }

  static const int _adEveryPosts = 30;

  Widget _feedAdSlot() {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: AdBannerSlot(active: widget.active),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _FeedSkeleton();
    _measureFilter();
    final posts = _visiblePosts;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return AppScaffold(
      backgroundColor: Colors.transparent,
      body: Semantics(
        container: true,
        header: true,
        label: UiText.t(context, 'Post'),
        child: Stack(
          children: [
            Positioned.fill(
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final contentWidth = math.min(constraints.maxWidth, 1360.0);
                  final columns = contentWidth >= 1000
                      ? 3
                      : (contentWidth >= 520 ? 2 : 1);
                  final hasMoreTile = _loadingMore || _loadMoreFailed;
                  final strip = _liveStrip(context);
                  if (posts.isEmpty) {
                    return Center(
                      child: SizedBox(
                        width: contentWidth,
                        height: constraints.maxHeight,
                        child: CustomScrollView(
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverPadding(
                              padding: EdgeInsets.only(
                                top: wide ? 72 : _filterHeight + 2,
                              ),
                              sliver: SliverToBoxAdapter(
                                child: wide ? const SizedBox.shrink() : strip,
                              ),
                            ),
                            const SliverToBoxAdapter(child: StoriesBar()),
                            SliverFillRemaining(
                              hasScrollBody: false,
                              child: _error != null
                                  ? _errorState()
                                  : _emptyState(),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  if (columns == 1) {
                    return Center(
                      child: SizedBox(
                        width: contentWidth,
                        height: constraints.maxHeight,
                        child: CustomScrollView(
                          controller: _scroll,
                          dragStartBehavior: DragStartBehavior.down,
                          physics: const AlwaysScrollableScrollPhysics(),
                          slivers: [
                            SliverPadding(
                              padding: EdgeInsets.only(
                                top: wide ? 72 : _filterHeight + 2,
                              ),
                              sliver: SliverToBoxAdapter(
                                child: wide ? const SizedBox.shrink() : strip,
                              ),
                            ),
                            const SliverToBoxAdapter(child: StoriesBar()),
                            SliverPadding(
                              padding: EdgeInsets.only(
                                top: 2,
                                bottom: 88 +
                                    MediaQuery.viewPaddingOf(context).bottom,
                              ),
                              sliver: SliverList.builder(
                                itemCount:
                                    posts.length +
                                    (posts.length ~/ _adEveryPosts) +
                                    (hasMoreTile ? 1 : 0),
                                itemBuilder: (context, index) {
                                  if (hasMoreTile &&
                                      index ==
                                          posts.length +
                                              (posts.length ~/ _adEveryPosts)) {
                                    return _loadMoreTile(context);
                                  }
                                  if ((index + 1) % (_adEveryPosts + 1) == 0) {
                                    return Column(
                                      children: [
                                        const Divider(),
                                        _feedAdSlot(),
                                        const Divider(),
                                      ],
                                    );
                                  }
                                  final postIndex =
                                      index -
                                      ((index + 1) ~/ (_adEveryPosts + 1));
                                  if (postIndex >= posts.length) {
                                    return _loadMoreTile(context);
                                  }
                                  return _buildPostCard(
                                    posts[postIndex],
                                    fullBleed: true,
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }
                  const spacing = 10.0;
                  return Center(
                    child: SizedBox(
                      width: contentWidth,
                      height: constraints.maxHeight,
                      child: CustomScrollView(
                        controller: _scroll,
                        dragStartBehavior: DragStartBehavior.down,
                        physics: const AlwaysScrollableScrollPhysics(),
                        slivers: [
                          SliverPadding(
                            padding: EdgeInsets.only(
                              top: wide ? 72 : _filterHeight + 2,
                            ),
                            sliver: SliverToBoxAdapter(
                              child: wide ? const SizedBox.shrink() : strip,
                            ),
                          ),
                          const SliverToBoxAdapter(child: StoriesBar()),
                          SliverPadding(
                            padding: EdgeInsets.fromLTRB(
                              12,
                              2,
                              12,
                              100 + MediaQuery.viewPaddingOf(context).bottom,
                            ),
                            sliver: SliverMasonryGrid.count(
                              crossAxisCount: columns,
                              mainAxisSpacing: spacing,
                              crossAxisSpacing: spacing,
                              childCount:
                                  posts.length +
                                  (posts.length ~/ _adEveryPosts) +
                                  (hasMoreTile ? 1 : 0),
                              itemBuilder: (context, index) {
                                if (hasMoreTile &&
                                    index ==
                                        posts.length +
                                            (posts.length ~/ _adEveryPosts)) {
                                  return Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: _loadMoreTile(context),
                                    ),
                                  );
                                }
                                if ((index + 1) % (_adEveryPosts + 1) == 0) {
                                  return Card(child: _feedAdSlot());
                                }
                                final postIndex =
                                    index -
                                    ((index + 1) ~/ (_adEveryPosts + 1));
                                if (postIndex >= posts.length) {
                                  return Card(
                                    child: Padding(
                                      padding: const EdgeInsets.all(8),
                                      child: _loadMoreTile(context),
                                    ),
                                  );
                                }
                                return _buildPostCard(
                                  posts[postIndex],
                                  grid: true,
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),
            ),
            if (!wide)
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                height: 110,
                child: IgnorePointer(
                  child: Container(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        stops: const [0, 0.55, 1],
                        colors: [
                          _tone(context).surface.withValues(alpha: 0),
                          _tone(context).surface.withValues(alpha: 0.35),
                          _tone(context).surface.withValues(alpha: 0.55),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            Positioned(
              left: 0,
              right: 0,
              top: 0,
              height: wide ? 80 : _filterHeight + 16,
              child: IgnorePointer(
                child: ValueListenableBuilder<bool>(
                  valueListenable: _filterElevated,
                  builder: (context, elevated, _) => AnimatedOpacity(
                    opacity: elevated ? 1 : 0,
                    duration: const Duration(milliseconds: 180),
                    child: Container(
                      decoration: BoxDecoration(
                        gradient: LinearGradient(
                          begin: Alignment.topCenter,
                          end: Alignment.bottomCenter,
                          stops: const [0, 0.72, 1],
                          colors: [
                            _tone(context).surface.withValues(alpha: 0.38),
                            _tone(context).surface.withValues(alpha: 0.24),
                            _tone(context).surface.withValues(alpha: 0),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            if (_newPosts.isNotEmpty)
              Positioned(
                left: 0,
                right: 0,
                top: _filterHeight + 4,
                child: Center(
                  child: FilledButton(
                    onPressed: _showNewPosts,
                    style: ButtonStyle(
                      padding: const WidgetStatePropertyAll(
                        EdgeInsets.symmetric(horizontal: 14, vertical: 7),
                      ),
                      shape: WidgetStatePropertyAll(
                        RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(20),
                        ),
                      ),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(FluentIcons.up, size: 15),
                        const SizedBox(width: 4),
                        Text(
                          UiText.t(context, '{0} post baru', [
                            '${_newPosts.length}',
                          ]),
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            if (wide)
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Container(
                  height: 72,
                  padding: const EdgeInsets.fromLTRB(12, 2, 12, 2),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 1360),
                      child: LayoutBuilder(
                        builder: (context, header) {
                          final w = header.maxWidth;
                          final trayWidth = (((w - 216) / 2) - 24).clamp(
                            120.0,
                            320.0,
                          );
                          return Stack(
                            alignment: Alignment.center,
                            children: [
                              Align(
                                alignment: Alignment.centerLeft,
                                child: SizedBox(
                                  width: trayWidth,
                                  height: 64,
                                  child: Center(
                                    child: _liveStrip(context, compact: true),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.center,
                                child: Container(
                                  key: _filterKey,
                                  padding: const EdgeInsets.symmetric(
                                    vertical: 4,
                                  ),
                                  child: ValueListenableBuilder<bool>(
                                    valueListenable: _filterElevated,
                                    builder: (context, elevated, _) =>
                                        ConstrainedBox(
                                          constraints: const BoxConstraints(
                                            maxWidth: 360,
                                          ),
                                          child: _scopeChips(
                                            context,
                                            elevated: elevated,
                                          ),
                                        ),
                                  ),
                                ),
                              ),
                              Align(
                                alignment: Alignment.centerRight,
                                child: Row(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    _refreshAction(context),
                                    const SizedBox(width: 6),
                                    _reelsAction(context),
                                    const SizedBox(width: 6),
                                    _createPostAction(context),
                                  ],
                                ),
                              ),
                            ],
                          );
                        },
                      ),
                    ),
                  ),
                ),
              )
            else ...[
              Positioned(
                left: 0,
                right: 0,
                top: 0,
                child: Container(
                  key: _filterKey,
                  padding: const EdgeInsets.fromLTRB(12, 4, 164, 4),
                  decoration: const BoxDecoration(color: Colors.transparent),
                  child: ValueListenableBuilder<bool>(
                    valueListenable: _filterElevated,
                    builder: (context, elevated, _) => Align(
                      alignment: AlignmentDirectional.centerStart,
                      child: ConstrainedBox(
                        constraints: const BoxConstraints(maxWidth: 360),
                        child: _scopeChips(
                          context,
                          elevated: elevated,
                          fitWidth: false,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(right: 12, top: 4, child: _createPostAction(context)),
              Positioned(right: 62, top: 4, child: _reelsAction(context)),
              Positioned(right: 112, top: 4, child: _refreshAction(context)),
            ],
          ],
        ),
      ),
    );
  }
}

String visibilityLabel(BuildContext context, Object? visibility) {
  final value = '${visibility ?? 'nearby'}';
  if (value == 'public') return UiText.t(context, 'Publik');
  if (value == 'contacts') return UiText.t(context, 'Kontak');
  return UiText.t(context, 'Sekitar');
}

IconData visibilityIcon(Object? visibility) {
  final value = '${visibility ?? 'nearby'}';
  if (value == 'public') return FluentIcons.globe;
  if (value == 'contacts') return FluentIcons.people;
  return FluentIcons.location;
}

class _MetaChip extends StatelessWidget {
  const _MetaChip({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final scheme = _tone(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 5, vertical: 1),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(5),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 11, color: scheme.onSurfaceVariant),
          const SizedBox(width: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 11,
              fontWeight: FontWeight.w600,
              color: scheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }
}

class _PostCard extends StatelessWidget {
  const _PostCard({
    required this.post,
    this.fullBleed = false,
    this.grid = false,
    this.own = false,
    required this.onLike,
    required this.onComments,
    required this.onOpen,
    required this.onProfile,
    this.onChat,
    this.onRoute,
    this.onEdit,
    this.onDelete,
    this.saved = false,
    this.onSave,
    this.onShare,
    this.onCopyLink,
    this.onReport,
    this.onHide,
  });

  final Map<String, dynamic> post;
  final bool fullBleed;
  final bool grid;
  final bool own;
  final VoidCallback onLike;
  final VoidCallback onComments;
  final VoidCallback onOpen;
  final VoidCallback onProfile;
  final VoidCallback? onChat;
  final VoidCallback? onRoute;
  final VoidCallback? onEdit;
  final VoidCallback? onDelete;
  final bool saved;
  final VoidCallback? onSave;
  final VoidCallback? onShare;
  final VoidCallback? onCopyLink;
  final VoidCallback? onReport;
  final VoidCallback? onHide;

  String _metaLine(
    BuildContext context,
    Map<String, dynamic> account,
    bool showDistance,
    String distanceLabel,
  ) {
    final parts = <String>[
      '@${account['handle'] ?? ''}',
      timeAgo(post['created_at']),
    ];
    return parts.join(' · ');
  }

  @override
  Widget build(BuildContext context) {
    final account = post['account'] is Map
        ? Map<String, dynamic>.from(post['account'] as Map)
        : <String, dynamic>{};
    final media = post['media'] is List ? post['media'] as List : const [];
    final token = context.read<AuthStore>().api.accessToken;
    final headers = token == null
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    final liked = post['liked'] == true;
    final type = account['type_code'] as String?;
    final source = post['feed_source'] as String?;
    final isOwnSource = own || source == 'own';
    final distance = post['distance_m'];
    final distanceLabel = formatDistance(distance);
    final showDistance = !isOwnSource;
    final bleed = fullBleed || grid;
    final content = Padding(
      padding: bleed
          ? const EdgeInsets.fromLTRB(0, 5, 0, 2)
          : const EdgeInsets.fromLTRB(12, 8, 12, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Padding(
            padding: EdgeInsets.symmetric(horizontal: bleed ? 10 : 0),
            child: Row(
              children: [
                GestureDetector(
                  onTap: onProfile,
                  child: AccountTypeAvatar(
                    account: account,
                    radius: 15,
                    token: token,
                    showBadge: true,
                    persist: false,
                    backgroundColor: typeColor(
                      context,
                      type,
                    ).withValues(alpha: 0.15),
                    foregroundColor: typeColor(context, type),
                  ),
                ),
                const SizedBox(width: 7),
                Expanded(
                  child: GestureDetector(
                    onTap: onProfile,
                    behavior: HitTestBehavior.opaque,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Flexible(
                              child: Text(
                                '${account['display_name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (account['verified'] == true &&
                                (type == null || type == 'personal')) ...[
                              const SizedBox(width: 4),
                              Icon(
                                FluentIcons.check_mark,
                                size: 14,
                                color: context.sekitar.success,
                              ),
                            ],
                          ],
                        ),
                        Padding(
                          padding: EdgeInsets.zero,
                          child: Wrap(
                            spacing: 5,
                            runSpacing: 2,
                            crossAxisAlignment: WrapCrossAlignment.center,
                            children: [
                              Text(
                                _metaLine(
                                  context,
                                  account,
                                  showDistance,
                                  distanceLabel,
                                ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  color: _tone(context).onSurfaceVariant,
                                ),
                              ),
                              _MetaChip(
                                icon: visibilityIcon(post['visibility']),
                                label: visibilityLabel(
                                  context,
                                  post['visibility'],
                                ),
                              ),
                              if (showDistance && distanceLabel.isNotEmpty)
                                _MetaChip(
                                  icon: FluentIcons.location,
                                  label: distanceLabel,
                                ),
                              if (post['is_promo'] == true) ...[
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 2,
                                  ),
                                  decoration: BoxDecoration(
                                    color: context.sekitar.warning,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    UiText.t(context, 'Promo'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 11,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if ('${post['promo_text'] ?? ''}'
                                    .trim()
                                    .isNotEmpty)
                                  ConstrainedBox(
                                    constraints: const BoxConstraints(
                                      maxWidth: 170,
                                    ),
                                    child: Text(
                                      '${post['promo_text']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color:
                                            FluentTheme.of(
                                                  context,
                                                ).brightness ==
                                                Brightness.dark
                                            ? context.sekitar.warningContainer
                                            : context
                                                  .sekitar
                                                  .onWarningContainer,
                                      ),
                                    ),
                                  ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                _MenuIconButton(
                  icon: FluentIcons.more,
                  tooltip: UiText.t(context, 'Aksi post'),
                  items: [
                    if (onEdit != null)
                      MenuFlyoutItem(
                        leading: const Icon(FluentIcons.edit, size: 14),
                        text: Text(UiText.t(context, 'Edit caption')),
                        onPressed: onEdit,
                      ),
                    if (onDelete != null)
                      MenuFlyoutItem(
                        leading: const Icon(FluentIcons.delete, size: 14),
                        text: Text(UiText.t(context, 'Hapus post')),
                        onPressed: onDelete,
                      ),
                    if (onEdit != null || onDelete != null)
                      const MenuFlyoutSeparator(),
                    MenuFlyoutItem(
                      leading: Icon(
                        saved
                            ? FluentIcons.single_bookmark_solid
                            : FluentIcons.single_bookmark,
                        size: 14,
                      ),
                      text: Text(
                        UiText.t(context, saved ? 'Disimpan' : 'Simpan'),
                      ),
                      onPressed: onSave,
                    ),
                    MenuFlyoutItem(
                      leading: const Icon(FluentIcons.share, size: 14),
                      text: Text(UiText.t(context, 'Bagikan')),
                      onPressed: onShare,
                    ),
                    MenuFlyoutItem(
                      leading: const Icon(FluentIcons.link, size: 14),
                      text: Text(UiText.t(context, 'Salin tautan')),
                      onPressed: onCopyLink,
                    ),
                    if (onReport != null)
                      MenuFlyoutItem(
                        leading: const Icon(FluentIcons.flag, size: 14),
                        text: Text(UiText.t(context, 'Laporkan post')),
                        onPressed: onReport,
                      ),
                    if (onHide != null)
                      MenuFlyoutItem(
                        leading: const Icon(FluentIcons.hide, size: 14),
                        text: Text(UiText.t(context, 'Sembunyikan post')),
                        onPressed: onHide,
                      ),
                  ],
                ),
              ],
            ),
          ),
          if ('${post['caption'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 5),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: bleed ? 10 : 0),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final caption = '${post['caption']}';
                  const captionStyle = TextStyle(fontSize: 13.5, height: 1.3);
                  final painter = TextPainter(
                    text: TextSpan(text: caption, style: captionStyle),
                    maxLines: 6,
                    textDirection: Directionality.of(context),
                  )..layout(maxWidth: constraints.maxWidth);
                  final overflows = painter.didExceedMaxLines;
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      GestureDetector(
                        onTap: onOpen,
                        child: Text(
                          caption,
                          maxLines: 6,
                          overflow: TextOverflow.ellipsis,
                          style: captionStyle,
                        ),
                      ),
                      if (overflows)
                        Padding(
                          padding: EdgeInsets.only(left: bleed ? 0 : 0),
                          child: HyperlinkButton(
                            onPressed: onOpen,
                            style: ButtonStyle(
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.symmetric(horizontal: 4),
                              ),
                              foregroundColor: WidgetStatePropertyAll(
                                _tone(context).primary,
                              ),
                            ),
                            child: Text(
                              UiText.t(context, 'Selengkapnya'),
                              style: const TextStyle(fontSize: 12),
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
            ),
          ],
          if (media.isNotEmpty) ...[
            const SizedBox(height: 6),
            _PostMediaCarousel(
              media: media,
              headers: headers,
              filter: '${post['filter'] ?? 'none'}',
              maxHeight: grid
                  ? (MediaQuery.sizeOf(context).height < 500 ? 132.0 : 180.0)
                  : (MediaQuery.sizeOf(context).height * 0.34).clamp(
                      150.0,
                      290.0,
                    ),
            ),
          ],
          const SizedBox(height: 2),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: bleed ? 4 : 0),
            child: Wrap(
              spacing: 0,
              runSpacing: 0,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _ActionButton(
                  icon: liked ? FluentIcons.heart_fill : FluentIcons.heart,
                  color: liked ? context.sekitar.danger : null,
                  count: '${post['like_count'] ?? 0}',
                  onTap: onLike,
                  label: UiText.t(context, 'Suka'),
                ),
                _ActionButton(
                  icon: FluentIcons.comment,
                  count: '${post['comment_count'] ?? 0}',
                  onTap: onComments,
                  label: UiText.t(context, 'Komentar'),
                ),
                _IconButton(
                  icon: saved
                      ? FluentIcons.single_bookmark_solid
                      : FluentIcons.single_bookmark,
                  color: saved ? _tone(context).primary : null,
                  onTap: onSave,
                  tooltip: UiText.t(context, saved ? 'Disimpan' : 'Simpan'),
                ),
                _IconButton(
                  icon: FluentIcons.share,
                  onTap: onShare,
                  tooltip: UiText.t(context, 'Bagikan'),
                ),
                if (!own && type != null && type != 'personal') ...[
                  if (onChat != null)
                    _InlineAction(
                      onPressed: onChat!,
                      icon: FluentIcons.chat,
                      label: UiText.t(context, 'Chat'),
                    ),
                  if (onRoute != null &&
                      account['lat'] is num &&
                      account['lng'] is num)
                    _InlineAction(
                      onPressed: onRoute!,
                      icon: FluentIcons.map_pin,
                      label: UiText.t(context, 'Rute'),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    if (grid || fullBleed) {
      final scheme = _tone(context);
      final panel = Container(
        decoration: BoxDecoration(
          color: scheme.surfaceContainerHigh,
          borderRadius: BorderRadius.circular(8),
        ),
        // Paint the border in the foreground so photo/media content can never
        // cover it (important for the dark-mode panel outline).
        foregroundDecoration: BoxDecoration(
          borderRadius: BorderRadius.circular(8),
          // Use the subtle divider token as-is; overriding its alpha with
          // withValues() made the outline too harsh, especially in dark mode.
          border: Border.all(color: scheme.outlineVariant),
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: content,
        ),
      );
      if (grid) return panel;
      return Padding(
        padding: const EdgeInsets.fromLTRB(8, 4, 8, 4),
        child: panel,
      );
    }
    return Card(
      margin: EdgeInsets.zero,
      padding: EdgeInsets.zero,
      child: content,
    );
  }
}

class _InlineAction extends StatelessWidget {
  const _InlineAction({
    required this.onPressed,
    required this.icon,
    required this.label,
  });

  final VoidCallback onPressed;
  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Button(
      onPressed: onPressed,
      style: ButtonStyle(
        backgroundColor: const WidgetStatePropertyAll(Colors.transparent),
        padding: const WidgetStatePropertyAll(
          EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        ),
        shape: WidgetStatePropertyAll(
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(4)),
        ),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 16),
          const SizedBox(width: 4),
          Text(label, style: const TextStyle(fontSize: 12)),
        ],
      ),
    );
  }
}

class _MenuIconButton extends StatefulWidget {
  const _MenuIconButton({
    required this.icon,
    required this.tooltip,
    required this.items,
  });

  final IconData icon;
  final String tooltip;
  final List<MenuFlyoutItemBase> items;

  @override
  State<_MenuIconButton> createState() => _MenuIconButtonState();
}

class _MenuIconButtonState extends State<_MenuIconButton> {
  final FlyoutController _controller = FlyoutController();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FlyoutTarget(
      controller: _controller,
      child: Tooltip(
        message: widget.tooltip,
        child: IconButton(
          icon: Icon(widget.icon, size: 18),
          onPressed: () => _controller.showFlyout<void>(
            placementMode: FlyoutPlacementMode.bottomRight,
            builder: (_) => appMenuFlyout(items: widget.items),
          ),
        ),
      ),
    );
  }
}

/// Detects a tap without joining the gesture arena, so dragging on a photo
/// immediately scrolls the list (no ~1s hold waiting for tap/double-tap).
class _PhotoTapRegion extends StatefulWidget {
  const _PhotoTapRegion({required this.child, required this.onTap});

  final Widget child;
  final VoidCallback onTap;

  @override
  State<_PhotoTapRegion> createState() => _PhotoTapRegionState();
}

class _PhotoTapRegionState extends State<_PhotoTapRegion> {
  int? _pointer;
  Offset? _down;
  bool _moved = false;

  @override
  Widget build(BuildContext context) {
    return Listener(
      behavior: HitTestBehavior.opaque,
      onPointerDown: (event) {
        _pointer = event.pointer;
        _down = event.position;
        _moved = false;
      },
      onPointerMove: (event) {
        if (event.pointer != _pointer || _down == null) return;
        if ((event.position - _down!).distance > 14) _moved = true;
      },
      onPointerUp: (event) {
        if (event.pointer != _pointer) return;
        final tap = !_moved;
        _pointer = null;
        _down = null;
        if (tap) widget.onTap();
      },
      onPointerCancel: (event) {
        if (event.pointer == _pointer) {
          _pointer = null;
          _down = null;
        }
      },
      child: widget.child,
    );
  }
}

class _PostMediaCarousel extends StatefulWidget {
  const _PostMediaCarousel({
    required this.media,
    required this.headers,
    this.filter = 'none',
    this.maxHeight = 390,
  });

  final List media;
  final Map<String, String>? headers;
  final String filter;
  final double maxHeight;

  @override
  State<_PostMediaCarousel> createState() => _PostMediaCarouselState();
}

class _PostMediaCarouselState extends State<_PostMediaCarousel> {
  final PageController _controller = PageController();
  int _index = 0;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  double _aspectRatio(dynamic item) {
    if (item is! Map) return 4 / 3;
    final w = (item['width'] as num?)?.toDouble() ?? 0;
    final h = (item['height'] as num?)?.toDouble() ?? 0;
    if (w > 0 && h > 0) return w / h;
    return 4 / 3;
  }

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    if (media.isEmpty) return const SizedBox.shrink();
    final current = media[_index.clamp(0, media.length - 1)];
    final ratio = _aspectRatio(current);
    Widget photo(int index) {
      final item = media[index];
      final url = item is Map ? '${item['url'] ?? ''}' : '';
      final mime = item is Map ? '${item['mime'] ?? ''}' : '';
      if (mime.startsWith('video/')) {
        return ReelFilterWrap(
          filter: widget.filter,
          child: VideoAttachment(
            key: ValueKey('video-$url'),
            url: AppConfig.absoluteUrl(url),
            headers: widget.headers,
            fit: BoxFit.contain,
          ),
        );
      }
      return Semantics(
        image: true,
        label: '${UiText.t(context, 'Foto')} ${index + 1}/${media.length}',
        child: _PhotoTapRegion(
          onTap: () => showPhotoViewer(
            context,
            url: AppConfig.absoluteUrl(url),
            headers: widget.headers,
          ),
          child: AppNetworkImage(
            url: AppConfig.absoluteUrl(url),
            headers: widget.headers,
            fit: BoxFit.contain,
            lowQuality: true,
            thumbnailWidth: 600,
            showProgress: false,
          ),
        ),
      );
    }

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final minH = math.min(160.0, widget.maxHeight);
        final height = (width / ratio).clamp(minH, widget.maxHeight);
        final stack = Stack(
          fit: StackFit.expand,
          children: [
            // Static neutral backdrop: no duplicate image request and no
            // animated spinner while scrolling (keeps the list smooth).
            ColoredBox(color: _tone(context).surfaceContainerHighest),
            const ColoredBox(color: Color(0x44000000)),
            if (media.length == 1)
              photo(0)
            else
              PageView.builder(
                controller: _controller,
                itemCount: media.length,
                onPageChanged: (index) => setState(() => _index = index),
                itemBuilder: (context, index) => photo(index),
              ),
            if (media.length > 1) ...[
              Positioned(
                right: 8,
                top: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${_index + 1}/${media.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: 10,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var i = 0; i < media.length; i++)
                      Container(
                        width: i == _index ? 8 : 7,
                        height: i == _index ? 8 : 7,
                        margin: const EdgeInsets.symmetric(horizontal: 3),
                        decoration: BoxDecoration(
                          color: i == _index
                              ? Colors.white
                              : Colors.white.withValues(alpha: 0.6),
                          shape: BoxShape.circle,
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.38),
                              blurRadius: 2,
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ],
        );
        if (media.length == 1) {
          return SizedBox(height: height, width: double.infinity, child: stack);
        }
        return AnimatedContainer(
          duration: const Duration(milliseconds: 220),
          curve: Curves.easeOut,
          height: height,
          width: double.infinity,
          child: stack,
        );
      },
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  Widget _card(BuildContext context, Color color) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 30,
                height: 30,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(height: 12, width: 140, color: color),
                    const SizedBox(height: 6),
                    Container(height: 9, width: 90, color: color),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Container(height: 12, width: double.infinity, color: color),
          const SizedBox(height: 6),
          Container(height: 12, width: 240, color: color),
          const SizedBox(height: 10),
          AspectRatio(
            aspectRatio: 4 / 3,
            child: Container(width: double.infinity, color: color),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Container(height: 14, width: 56, color: color),
              const SizedBox(width: 12),
              Container(height: 14, width: 56, color: color),
            ],
          ),
        ],
      ),
    );
  }

  Widget _actionPlaceholder(Color color) {
    return Container(
      width: 44,
      height: 44,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(4),
      ),
    );
  }

  Widget _filterPlaceholder(Color color, double width) {
    return Container(
      width: width,
      height: 44,
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(20),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = _tone(context);
    final color = scheme.surfaceContainerHighest;
    final wide = MediaQuery.sizeOf(context).width >= 700;
    return AppScaffold(
      backgroundColor: Colors.transparent,
      body: LayoutBuilder(
        builder: (context, constraints) {
          final contentWidth = math.min(constraints.maxWidth, 1360.0);
          final columns = contentWidth >= 1000
              ? 3
              : (contentWidth >= 520 ? 2 : 1);
          final cardWidth = columns == 1
              ? contentWidth
              : (contentWidth - 24 - 10 * (columns - 1)) / columns;
          return Stack(
            children: [
              ListView(
                physics: const AlwaysScrollableScrollPhysics(),
                padding: EdgeInsets.only(top: wide ? 84 : 54, bottom: 100),
                children: [
                  if (columns == 1)
                    for (var i = 0; i < 3; i++) ...[
                      if (i > 0) const Divider(),
                      _card(context, color),
                    ]
                  else
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 12),
                      child: Wrap(
                        spacing: 10,
                        runSpacing: 10,
                        children: [
                          for (var i = 0; i < columns * 2; i++)
                            SizedBox(
                              width: cardWidth,
                              child: Container(
                                decoration: BoxDecoration(
                                  color: scheme.surfaceContainerLow,
                                  borderRadius: BorderRadius.circular(8),
                                  border: Border.all(
                                    color: scheme.outlineVariant,
                                  ),
                                ),
                                child: _card(context, color),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              ),
              if (!wide) ...[
                Positioned(
                  left: 12,
                  top: 4,
                  child: _filterPlaceholder(color, 184),
                ),
                Positioned(right: 12, top: 4, child: _actionPlaceholder(color)),
                Positioned(right: 62, top: 4, child: _actionPlaceholder(color)),
                Positioned(
                  right: 112,
                  top: 4,
                  child: _actionPlaceholder(color),
                ),
              ] else ...[
                Positioned(
                  left: 24,
                  top: 14,
                  child: Row(
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: 8),
                        Container(
                          width: 40,
                          height: 40,
                          decoration: BoxDecoration(
                            shape: BoxShape.circle,
                            color: color,
                          ),
                        ),
                      ],
                    ],
                  ),
                ),
                Positioned(
                  right: 24,
                  top: 14,
                  child: Row(
                    children: [
                      _actionPlaceholder(color),
                      const SizedBox(width: 6),
                      _actionPlaceholder(color),
                      const SizedBox(width: 6),
                      _actionPlaceholder(color),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: 8,
                  child: Center(child: _filterPlaceholder(color, 216)),
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _IconButton extends StatelessWidget {
  const _IconButton({
    required this.icon,
    required this.onTap,
    this.color,
    this.tooltip,
  });

  final IconData icon;
  final VoidCallback? onTap;
  final Color? color;
  final String? tooltip;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? _tone(context).onSurfaceVariant;
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip ?? '',
        child: HoverButton(
          onPressed: onTap,
          builder: (context, states) => SizedBox(
            width: 44,
            height: 44,
            child: Center(
              child: AnimatedContainer(
                duration: const Duration(milliseconds: 120),
                width: 32,
                height: 32,
                decoration: BoxDecoration(
                  color: states.isHovered
                      ? tint.withValues(alpha: 0.10)
                      : Colors.transparent,
                  borderRadius: BorderRadius.circular(4),
                ),
                child: Icon(icon, size: 20, color: tint),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.count,
    required this.onTap,
    required this.label,
    this.color,
  });

  final IconData icon;
  final String count;
  final VoidCallback onTap;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    final tint = color ?? _tone(context).onSurfaceVariant;
    return Semantics(
      button: true,
      label: '$label $count',
      child: Tooltip(
        message: label,
        child: HoverButton(
          onPressed: onTap,
          builder: (context, states) => ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 180),
                    transitionBuilder: (child, animation) => ScaleTransition(
                      scale: Tween<double>(
                        begin: 0.8,
                        end: 1,
                      ).animate(animation),
                      child: FadeTransition(opacity: animation, child: child),
                    ),
                    child: Icon(
                      icon,
                      key: ValueKey<IconData>(icon),
                      size: 20,
                      color: tint,
                    ),
                  ),
                  const SizedBox(width: 3),
                  Text(count, style: TextStyle(fontSize: 12, color: tint)),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _Tone {
  const _Tone(this.context);
  final BuildContext context;

  FluentThemeData get _t => FluentTheme.of(context);
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainerLow => _t.cardColor;
  // List panels must be opaque: Fluent card/control fills are translucent
  // white overlays, so blend them over the theme surface once instead of
  // calling withValues(alpha:) (which drops the token's own alpha and can
  // turn cards near-white in dark mode).
  Color get surfaceContainerHigh =>
      Color.alphaBlend(_t.cardColor, _t.micaBackgroundColor);
  Color get surfaceContainerHighest =>
      Color.alphaBlend(_t.resources.controlFillColorDefault, _t.micaBackgroundColor);
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get primary => _t.accentColor.defaultBrushFor(_t.brightness);
  Color get onPrimary => _t.resources.textOnAccentFillColorPrimary;
  Color get primaryContainer =>
      _t.accentColor.defaultBrushFor(_t.brightness).withValues(alpha: 0.14);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _t.resources.systemFillColorCritical;
}

_Tone _tone(BuildContext context) => _Tone(context);
