import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'comments_sheet.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/reel_filter.dart';
import '../widgets/video_attachment.dart';
import '../theme.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Full-screen vertical video feed ("Reels").
class ReelsScreen extends StatefulWidget {
  const ReelsScreen({super.key});

  @override
  State<ReelsScreen> createState() => _ReelsScreenState();
}

class _ReelsScreenState extends State<ReelsScreen> {
  final PageController _controller = PageController();
  final List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  bool _loadingMore = false;
  bool _hasMore = true;
  int _index = 0;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _load({bool more = false}) async {
    if (more && (_loadingMore || !_hasMore || _posts.isEmpty)) return;
    if (more) {
      setState(() => _loadingMore = true);
    } else {
      setState(() {
        _loading = true;
        _error = null;
      });
    }
    try {
      final query = <String, String>{'limit': '12'};
      if (more && _posts.isNotEmpty) {
        final minId = _posts
            .map((p) => (p['post_id'] as num?)?.toInt() ?? 0)
            .fold<int>(1 << 30, (a, b) => a < b ? a : b);
        query['before_id'] = '$minId';
      }
      final data = await context.read<AuthStore>().api.get(
        'reels',
        query: query,
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        if (!more) _posts.clear();
        _posts.addAll(rows);
        _hasMore = data is Map && data['has_more'] == true;
        _loading = false;
        _loadingMore = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _loadingMore = false;
        if (!more) _error = apiErrorMessage(context, error);
      });
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> post) async {
    final liked = post['liked'] == true;
    final prevCount = (post['like_count'] as num?)?.toInt() ?? 0;
    setState(() {
      post['liked'] = !liked;
      post['like_count'] = liked
          ? (prevCount - 1).clamp(0, 1 << 30)
          : prevCount + 1;
    });
    try {
      final api = context.read<AuthStore>().api;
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
        post['like_count'] = prevCount;
      });
      showErrorSnack(context, error);
    }
  }

  String _videoUrl(Map<String, dynamic> post) {
    final media = post['media'] is List ? post['media'] as List : const [];
    for (final item in media) {
      if (item is Map && '${item['mime'] ?? ''}'.startsWith('video/')) {
        return AppConfig.absoluteUrl('${item['url'] ?? ''}');
      }
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final token = context.read<AuthStore>().api.accessToken;
    final headers = token == null
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    return AppScaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          children: [
            if (_loading)
              const Center(child: ProgressRing(activeColor: Colors.white))
            else if (_error != null || _posts.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        FluentIcons.video,
                        color: Colors.white.withValues(alpha: 0.55),
                        size: 44,
                      ),
                      const SizedBox(height: 10),
                      Text(
                        _error ?? UiText.t(context, 'Belum ada video.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 12),
                      FilledButton(
                        onPressed: () => _load(),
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
              )
            else
              PageView.builder(
                controller: _controller,
                scrollDirection: Axis.vertical,
                itemCount: _posts.length + (_hasMore ? 1 : 0),
                onPageChanged: (index) {
                  setState(() => _index = index);
                  if (index >= _posts.length - 2) _load(more: true);
                },
                itemBuilder: (context, index) {
                  if (index >= _posts.length) {
                    return Center(
                      child: _loadingMore
                          ? const ProgressRing(activeColor: Colors.white)
                          : Text(
                              UiText.t(context, 'Belum ada video lain.'),
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                              ),
                            ),
                    );
                  }
                  final post = _posts[index];
                  final account = post['account'] is Map
                      ? Map<String, dynamic>.from(post['account'] as Map)
                      : <String, dynamic>{};
                  final likes = (post['like_count'] as num?)?.toInt() ?? 0;
                  final comments =
                      (post['comment_count'] as num?)?.toInt() ?? 0;
                  final liked = post['liked'] == true;
                  final url = _videoUrl(post);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: url.isEmpty
                            ? Icon(
                                FluentIcons.video_off,
                                color: Colors.white.withValues(alpha: 0.55),
                                size: 48,
                              )
                            : ReelFilterWrap(
                                filter: '${post['filter'] ?? 'none'}',
                                child: VideoAttachment(
                                  key: ValueKey('reel-${post['post_id']}'),
                                  url: url,
                                  headers: headers,
                                  fit: BoxFit.contain,
                                  autoPlay: true,
                                  loop: true,
                                  paused: index != _index,
                                  showControls: true,
                                ),
                              ),
                      ),
                      Positioned(
                        top: 8,
                        left: 8,
                        right: 8,
                        child: Row(
                          children: [
                            Tooltip(
                              message: FluentLocalizations.of(
                                context,
                              ).backButtonTooltip,
                              child: SizedBox(
                                width: 40,
                                height: 40,
                                child: IconButton(
                                  style: ButtonStyle(
                                    padding: const WidgetStatePropertyAll(
                                      EdgeInsets.zero,
                                    ),
                                    foregroundColor:
                                        const WidgetStatePropertyAll(
                                          Colors.white,
                                        ),
                                    backgroundColor: WidgetStatePropertyAll(
                                      Colors.black.withValues(alpha: 0.28),
                                    ),
                                    shape: WidgetStatePropertyAll(
                                      RoundedRectangleBorder(
                                        borderRadius: BorderRadius.circular(4),
                                      ),
                                    ),
                                  ),
                                  onPressed: () =>
                                      Navigator.of(context).maybePop(),
                                  icon: const Icon(FluentIcons.back, size: 18),
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Text(
                              UiText.t(context, 'Reels'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const Spacer(),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 4,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.42),
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Text(
                                UiText.t(
                                  context,
                                  reelFilterById(
                                    '${post['filter'] ?? 'none'}',
                                  ).labelKey,
                                ),
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 10.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        right: 10,
                        bottom: 34,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            _ReelAction(
                              icon: liked
                                  ? FluentIcons.heart_fill
                                  : FluentIcons.heart,
                              label: '$likes',
                              tooltip: UiText.t(context, 'Suka'),
                              color: liked
                                  ? context.sekitar.danger
                                  : Colors.white,
                              onTap: () => _toggleLike(post),
                            ),
                            const SizedBox(height: 6),
                            _ReelAction(
                              icon: FluentIcons.comment,
                              label: '$comments',
                              tooltip: UiText.t(context, 'Komentar'),
                              onTap: () async {
                                await showAppSheet<void>(
                                  context: context,
                                  isScrollControlled: true,
                                  maxWidth: MediaQuery.sizeOf(context).width >
                                          MediaQuery.sizeOf(context).height
                                      ? 720
                                      : 620,
                                  builder: (_) => CommentsSheet(post: post),
                                );
                              },
                            ),
                            const SizedBox(height: 6),
                            _ReelAction(
                              icon: FluentIcons.share,
                              label: UiText.t(context, 'Bagikan'),
                              tooltip: UiText.t(context, 'Bagikan'),
                              onTap: () {
                                Share.share(
                                  'https://byderr.com/post/${post['post_id']}',
                                  subject: UiText.t(context, 'Reels'),
                                );
                              },
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 68,
                        bottom: 22,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Row(
                              children: [
                                AccountTypeAvatar(
                                  account: account,
                                  radius: 16,
                                  token: token,
                                  persist: false,
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: Text(
                                    '${account['display_name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      color: Colors.white,
                                      fontSize: 13.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if ('${post['caption'] ?? ''}'
                                .trim()
                                .isNotEmpty) ...[
                              const SizedBox(height: 6),
                              Text(
                                '${post['caption']}',
                                maxLines: 3,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 12.5,
                                  height: 1.3,
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    ],
                  );
                },
              ),
          ],
        ),
      ),
    );
  }
}

class _ReelAction extends StatelessWidget {
  const _ReelAction({
    required this.icon,
    required this.label,
    required this.tooltip,
    required this.onTap,
    this.color = Colors.white,
  });

  final IconData icon;
  final String label;
  final String tooltip;
  final VoidCallback onTap;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: tooltip,
      child: Tooltip(
        message: tooltip,
        child: HoverButton(
          onPressed: onTap,
          builder: (context, states) => ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 52, minHeight: 44),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, color: color, size: 24),
                const SizedBox(height: 2),
                Text(
                  label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    color: color,
                    fontSize: 10.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
