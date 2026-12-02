import 'package:flutter/material.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../chat/chat_room_screen.dart';
import '../map/directions_screen.dart';
import '../../services/direction_service.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/photo_viewer.dart';
import 'comments_sheet.dart';
import 'create_post_screen.dart';
import 'post_detail_screen.dart';

class FeedScreen extends StatefulWidget {
  const FeedScreen({super.key});

  @override
  State<FeedScreen> createState() => _FeedScreenState();
}

class _FeedScreenState extends State<FeedScreen> {
  final GlobalKey _filterKey = GlobalKey();
  double _filterHeight = 44;
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  String _scopeFilter = 'all';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final auth = context.read<AuthStore>();
    final api = auth.api;
    try {
      // Location is only used to filter posts around the viewer; asking for it
      // here does not broadcast the position to other users.
      final position = await LocationService.current();
      final query = <String, String>{'limit': '20'};
      if (position != null) {
        query['lat'] = '${position.latitude}';
        query['lng'] = '${position.longitude}';
        query['radius'] = '2000';
      }
      final data = await api.get('feed', query: query);
      if (!mounted) return;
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

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final liked = post['liked'] == true;
    final api = context.read<AuthStore>().api;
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
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openComments(Map<String, dynamic> post) async {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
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
    final caption = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(UiText.t(context, 'Edit post')),
        content: TextField(
          controller: controller,
          minLines: 3,
          maxLines: 6,
          maxLength: 2200,
          decoration: InputDecoration(
            labelText: UiText.t(context, 'Caption'),
          ),
        ),
        actions: [
          TextButton(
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
    if (caption == null || !mounted) return;
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .patch('posts/${post['post_id']}', {'caption': caption});
      if (!mounted) return;
      if (data['post'] is Map) {
        final fresh = Map<String, dynamic>.from(data['post'] as Map);
        setState(() {
          final index =
              _posts.indexWhere((item) => item['post_id'] == post['post_id']);
          if (index >= 0) _posts[index] = fresh;
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deletePost(Map<String, dynamic> post) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(UiText.t(context, 'Hapus post?')),
        content: Text(
          UiText.t(context, 'Post akan dihapus dari feed dan profil.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(UiText.t(context, 'Batal')),
          ),
          FilledButton(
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
    await _reloadPost(post['post_id'] as int);
  }

  Future<void> _createPost() async {
    if (context.read<AuthStore>().activeAccount == null) {
      showErrorSnack(context, UiText.t(context, 'Pilih akun terlebih dahulu.'));
      return;
    }
    final created = await Navigator.of(context).push<bool>(
      MaterialPageRoute(builder: (_) => const CreatePostScreen()),
    );
    if (created == true && mounted) _load();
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
        MaterialPageRoute<void>(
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
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AlertDialog(
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [active.name, target.name],
            ),
          ),
          actions: [
            TextButton(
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
      MaterialPageRoute<void>(
        builder: (_) => DirectionsScreen(target: target),
      ),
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
    return ListView(
      children: [
        const SizedBox(height: 110),
        const Icon(Icons.photo_library_outlined, size: 44),
        const SizedBox(height: 10),
        Center(child: Text(UiText.t(context, 'Belum ada post di sekitar'))),
        const SizedBox(height: 4),
        Center(
          child: Text(
            UiText.t(context, 'Post dari kontak dan akun dalam radius 2 km.'),
            style: const TextStyle(fontSize: 12),
          ),
        ),
      ],
    );
  }

  List<Map<String, dynamic>> get _visiblePosts {
    if (_scopeFilter == 'all') return _posts;
    return _posts
        .where((post) => '${post['feed_source'] ?? ''}' == _scopeFilter)
        .toList();
  }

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

  Widget _scopeChips(BuildContext context) {
    const scopes = <String>['all', 'nearby', 'contact'];
    return SizedBox(
      height: 38,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        children: [
          for (final scope in scopes)
            Padding(
              padding: const EdgeInsets.only(right: 6),
              child: FilterChip(
                selected: _scopeFilter == scope,
                label: Text(
                  scope == 'all'
                      ? UiText.t(context, 'Semua')
                      : scope == 'nearby'
                          ? UiText.t(context, 'Sekitar')
                          : UiText.t(context, 'Kontak'),
                  style: const TextStyle(fontSize: 11),
                ),
                visualDensity: VisualDensity.compact,
                materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                onSelected: (_) => setState(() => _scopeFilter = scope),
              ),
            ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_loading) return const _FeedSkeleton();
    _measureFilter();
    final posts = _visiblePosts;
    return Scaffold(
      backgroundColor: Colors.transparent,
      floatingActionButton: Padding(
        padding: EdgeInsets.only(
          bottom: MediaQuery.sizeOf(context).width < 700
              ? 86 + MediaQuery.viewPaddingOf(context).bottom
              : 0,
        ),
        child: FloatingActionButton(
          onPressed: _createPost,
          tooltip: UiText.t(context, 'Buat post'),
          child: const Icon(Icons.add_a_photo_outlined),
        ),
      ),
      body: Stack(
        children: [
          Positioned.fill(
            child: LayoutBuilder(
              builder: (context, constraints) {
                // Tablets in landscape show the feed as a grid of columns and rows.
                // The shell leaves room for the tablet navigation rail, so use
                // lower breakpoints than the raw screen width.
                final columns = constraints.maxWidth >= 1000
                    ? 3
                    : (constraints.maxWidth >= 520 ? 2 : 1);
                if (posts.isEmpty) {
                  return ReadableWidth(
                    maxWidth: 760,
                    child: RefreshIndicator(
                      onRefresh: _load,
                      child: Padding(
                        padding: const EdgeInsets.only(top: 48),
                        child: _emptyState(),
                      ),
                    ),
                  );
                }
                if (columns == 1) {
                  return RefreshIndicator(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding:
                          EdgeInsets.only(top: _filterHeight + 14, bottom: 130),
                      itemCount: posts.length,
                      separatorBuilder: (_, __) =>
                          const Divider(height: 1, thickness: 0.5),
                      itemBuilder: (context, index) =>
                          _buildPostCard(posts[index], fullBleed: true),
                    ),
                  );
                }
                const spacing = 10.0;
                return RefreshIndicator(
                  onRefresh: _load,
                  child: MasonryGridView.count(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding:
                        EdgeInsets.fromLTRB(12, _filterHeight + 14, 12, 130),
                    crossAxisCount: columns,
                    mainAxisSpacing: spacing,
                    crossAxisSpacing: spacing,
                    itemCount: posts.length,
                    itemBuilder: (context, index) =>
                        _buildPostCard(posts[index], grid: true),
                  ),
                );
              },
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            top: 0,
            child: Container(
              key: _filterKey,
              padding: const EdgeInsets.only(bottom: 4),
              decoration: const BoxDecoration(color: Colors.transparent),
              child: _scopeChips(context),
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

  String _metaLine(
    BuildContext context,
    Map<String, dynamic> account,
    bool showDistance,
    String distanceLabel,
  ) {
    final parts = <String>[
      '@${account['handle'] ?? ''}',
      if (showDistance && distanceLabel.isNotEmpty)
        UiText.t(context, '{0} dari kamu', [distanceLabel]),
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
    final showSourceBadge = source != null && !isOwnSource && !grid;
    final bleed = fullBleed || grid;
    final content = Padding(
      padding: bleed
          ? const EdgeInsets.fromLTRB(0, 8, 0, 4)
          : const EdgeInsets.fromLTRB(12, 10, 12, 8),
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
                    radius: 17,
                    token: token,
                    showBadge: true,
                    backgroundColor: typeColor(type).withValues(alpha: 0.15),
                    foregroundColor: typeColor(type),
                  ),
                ),
                const SizedBox(width: 8),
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
                                  fontSize: 14,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (account['verified'] == true &&
                                (type == null || type == 'personal')) ...[
                              const SizedBox(width: 4),
                              const Icon(
                                Icons.verified,
                                size: 14,
                                color: Color(0xFF16A34A),
                              ),
                            ],
                          ],
                        ),
                        Text(
                          _metaLine(
                              context, account, showDistance, distanceLabel),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            fontSize: 11,
                            color:
                                Theme.of(context).colorScheme.onSurfaceVariant,
                          ),
                        ),
                        if (post['is_promo'] == true)
                          Padding(
                            padding: const EdgeInsets.only(top: 3),
                            child: Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 1),
                                  decoration: BoxDecoration(
                                    color: const Color(0xFFF59E0B),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    UiText.t(context, 'Promo'),
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 9,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                ),
                                if ('${post['promo_text'] ?? ''}'
                                    .trim()
                                    .isNotEmpty) ...[
                                  const SizedBox(width: 5),
                                  Flexible(
                                    child: Text(
                                      '${post['promo_text']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 10,
                                        fontWeight: FontWeight.w600,
                                        color: Color(0xFFB45309),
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
                if (showSourceBadge)
                  _FeedSourceBadge(source: source, distance: distance as int?),
                if (onEdit != null || onDelete != null)
                  Transform.translate(
                    offset: const Offset(6, 0),
                    child: PopupMenuButton<String>(
                      padding: EdgeInsets.zero,
                      iconSize: 18,
                      tooltip: UiText.t(context, 'Aksi post'),
                      onSelected: (value) {
                        if (value == 'edit') onEdit?.call();
                        if (value == 'delete') onDelete?.call();
                      },
                      itemBuilder: (context) => [
                        if (onEdit != null)
                          PopupMenuItem(
                            value: 'edit',
                            child: Text(UiText.t(context, 'Edit caption')),
                          ),
                        if (onDelete != null)
                          PopupMenuItem(
                            value: 'delete',
                            child: Text(UiText.t(context, 'Hapus post')),
                          ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
          if ('${post['caption'] ?? ''}'.isNotEmpty) ...[
            const SizedBox(height: 7),
            Padding(
              padding: EdgeInsets.symmetric(horizontal: bleed ? 10 : 0),
              child: GestureDetector(
                onTap: onOpen,
                child: Text(
                  '${post['caption']}',
                  style: const TextStyle(fontSize: 14, height: 1.35),
                ),
              ),
            ),
          ],
          if (media.isNotEmpty) ...[
            const SizedBox(height: 8),
            _PostMediaCarousel(media: media, headers: headers),
          ],
          const SizedBox(height: 2),
          Padding(
            padding: EdgeInsets.symmetric(horizontal: bleed ? 10 : 0),
            child: Row(
              children: [
                _ActionButton(
                  icon: liked ? Icons.favorite : Icons.favorite_border,
                  color: liked ? Colors.red : null,
                  count: '${post['like_count'] ?? 0}',
                  onTap: onLike,
                ),
                const SizedBox(width: 14),
                _ActionButton(
                  icon: Icons.mode_comment_outlined,
                  count: '${post['comment_count'] ?? 0}',
                  onTap: onComments,
                ),
                if (!own && type != null && type != 'personal') ...[
                  const Spacer(),
                  if (onChat != null)
                    TextButton.icon(
                      onPressed: onChat,
                      icon: const Icon(Icons.chat_bubble_outline, size: 15),
                      label: Text(UiText.t(context, 'Chat'),
                          style: const TextStyle(fontSize: 11)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                  if (onRoute != null &&
                      account['lat'] is num &&
                      account['lng'] is num)
                    TextButton.icon(
                      onPressed: onRoute,
                      icon: const Icon(Icons.directions, size: 15),
                      label: Text(UiText.t(context, 'Rute'),
                          style: const TextStyle(fontSize: 11)),
                      style: TextButton.styleFrom(
                        visualDensity: VisualDensity.compact,
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                      ),
                    ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
    if (grid) {
      final scheme = Theme.of(context).colorScheme;
      return Card(
        elevation: 3,
        color: scheme.surfaceContainerHigh,
        shadowColor: Colors.black.withValues(alpha: 0.28),
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(color: scheme.outlineVariant, width: 0.8),
        ),
        child: content,
      );
    }
    return fullBleed
        ? Material(
            color: Theme.of(context).colorScheme.surface,
            child: content,
          )
        : Card(child: content);
  }
}

class _PostMediaCarousel extends StatefulWidget {
  const _PostMediaCarousel({required this.media, required this.headers});

  final List media;
  final Map<String, String>? headers;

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

  @override
  Widget build(BuildContext context) {
    final media = widget.media;
    return Stack(
      alignment: Alignment.bottomCenter,
      children: [
        AspectRatio(
          aspectRatio: 4 / 3,
          child: PageView.builder(
            controller: _controller,
            itemCount: media.length,
            onPageChanged: (index) => setState(() => _index = index),
            itemBuilder: (context, index) {
              final item = media[index];
              final url = item is Map ? '${item['url'] ?? ''}' : '';
              return GestureDetector(
                onTap: () => showPhotoViewer(
                  context,
                  url: AppConfig.absoluteUrl(url),
                  headers: widget.headers,
                ),
                child: AppNetworkImage(
                  url: AppConfig.absoluteUrl(url),
                  headers: widget.headers,
                  fit: BoxFit.cover,
                  lowQuality: true,
                  thumbnailWidth: 600,
                ),
              );
            },
          ),
        ),
        if (media.length > 1)
          Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                for (var i = 0; i < media.length; i++)
                  Container(
                    width: i == _index ? 7 : 6,
                    height: i == _index ? 7 : 6,
                    margin: const EdgeInsets.symmetric(horizontal: 2.5),
                    decoration: BoxDecoration(
                      color: i == _index
                          ? Colors.white
                          : Colors.white.withValues(alpha: 0.55),
                      shape: BoxShape.circle,
                      boxShadow: const [
                        BoxShadow(color: Colors.black26, blurRadius: 2),
                      ],
                    ),
                  ),
              ],
            ),
          ),
      ],
    );
  }
}

class _FeedSkeleton extends StatelessWidget {
  const _FeedSkeleton();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.surfaceContainerHighest;
    return ListView(
      padding: const EdgeInsets.only(bottom: 130),
      children: [
        for (var i = 0; i < 3; i++)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    CircleAvatar(radius: 18, backgroundColor: color),
                    const SizedBox(width: 10),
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
                Container(height: 180, width: double.infinity, color: color),
              ],
            ),
          ),
      ],
    );
  }
}

class _FeedSourceBadge extends StatelessWidget {
  const _FeedSourceBadge({required this.source, required this.distance});

  final String source;
  final int? distance;

  @override
  Widget build(BuildContext context) {
    late final String label;
    late final Color color;
    if (source == 'nearby') {
      final shown = formatDistance(distance);
      label = shown.isEmpty
          ? UiText.t(context, 'Sekitar')
          : UiText.t(context, 'Sekitar {0}', [shown]);
      color = Theme.of(context).colorScheme.primary;
    } else if (source == 'own') {
      return const SizedBox.shrink();
    } else if (source == 'contact') {
      return Tooltip(
        message: UiText.t(context, 'Kontak'),
        child: Icon(
          Icons.people_outline,
          size: 15,
          color: Theme.of(context).colorScheme.onSurfaceVariant,
        ),
      );
    } else if (source == 'recent') {
      label = UiText.t(context, 'Terbaru');
      color = const Color(0xFF475569);
    } else {
      label = UiText.t(context, 'Kontak');
      color = Colors.blueGrey;
    }
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(7),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (source == 'nearby') ...[
            Icon(Icons.near_me, size: 10, color: color),
            const SizedBox(width: 2),
          ],
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              fontWeight: FontWeight.w700,
              color: color,
            ),
          ),
        ],
      ),
    );
  }
}

class _ActionButton extends StatelessWidget {
  const _ActionButton({
    required this.icon,
    required this.count,
    required this.onTap,
    this.color,
  });

  final IconData icon;
  final String count;
  final VoidCallback onTap;
  final Color? color;

  @override
  Widget build(BuildContext context) {
    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
        child: Row(
          children: [
            Icon(icon, size: 19, color: color),
            const SizedBox(width: 4),
            Text(
              count,
              style: TextStyle(
                fontSize: 12,
                color: color ?? Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
