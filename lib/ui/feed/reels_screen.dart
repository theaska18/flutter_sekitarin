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
      post['like_count'] = liked ? (prevCount - 1).clamp(0, 1 << 30) : prevCount + 1;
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
              const Center(
                child: ProgressRing(activeColor: Colors.white),
              )
            else if (_error != null || _posts.isEmpty)
              Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(FluentIcons.video,
                          color: Colors.white.withValues(alpha: 0.55),
                          size: 44),
                      const SizedBox(height: 10),
                      Text(
                        _error ?? UiText.t(context, 'Belum ada video.'),
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                      ),
                      const SizedBox(height: 8),
                      HyperlinkButton(
                        onPressed: () => _load(),
                        style: ButtonStyle(
                          foregroundColor:
                              const WidgetStatePropertyAll(Colors.white),
                        ),
                        child: Text(
                          UiText.t(context, 'Coba lagi'),
                          style: const TextStyle(color: Colors.white),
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
                  final comments = (post['comment_count'] as num?)?.toInt() ?? 0;
                  final liked = post['liked'] == true;
                  final url = _videoUrl(post);
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Center(
                        child: url.isEmpty
                            ? Icon(FluentIcons.video_off,
                                color: Colors.white.withValues(alpha: 0.55),
                                size: 48)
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
                              message:
                                  FluentLocalizations.of(context).backButtonTooltip,
                              child: IconButton(
                                onPressed: () => Navigator.of(context).maybePop(),
                                icon: Icon(FluentIcons.back, color: Colors.white),
                              ),
                            ),
                            const SizedBox(width: 4),
                            Text(
                              UiText.t(context, 'Reels'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 16,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        top: 14,
                        right: 10,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.54),
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            UiText.t(
                              context,
                              reelFilterById('${post['filter'] ?? 'none'}')
                                  .labelKey,
                            ),
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 10.5,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                      ),
                      Positioned(
                        right: 10,
                        bottom: 34,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Tooltip(
                              message: UiText.t(context, 'Suka'),
                              child: IconButton(
                                onPressed: () => _toggleLike(post),
                                icon: Icon(
                                  liked ? FluentIcons.heart_fill : FluentIcons.heart,
                                  color: liked
                                      ? context.sekitar.danger
                                      : Colors.white,
                                  size: 30,
                                ),
                              ),
                            ),
                            Text(
                              '$likes',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 10),
                            Semantics(
                              button: true,
                              label: UiText.t(context, 'Komentar'),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () async {
                                  await showAppSheet<void>(
                                    context: context,
                                    isScrollControlled: true,
                                    builder: (_) => CommentsSheet(post: post),
                                  );
                                },
                                child: Column(
                                  children: [
                                    const Icon(
                                      FluentIcons.comment,
                                      color: Colors.white,
                                      size: 26,
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      '$comments',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                            const SizedBox(height: 10),
                            Semantics(
                              button: true,
                              label: UiText.t(context, 'Bagikan'),
                              child: GestureDetector(
                                behavior: HitTestBehavior.opaque,
                                onTap: () {
                                  Share.share(
                                    'https://byderr.com/post/${post['post_id']}',
                                    subject: UiText.t(context, 'Reels'),
                                  );
                                },
                                child: const Icon(
                                  FluentIcons.share,
                                  color: Colors.white,
                                  size: 25,
                                ),
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              UiText.t(context, 'Bagikan'),
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Positioned(
                        left: 12,
                        right: 72,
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
