import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:share_plus/share_plus.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_network_image.dart';
import '../widgets/reel_filter.dart';
import '../widgets/video_attachment.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

class PostDetailScreen extends StatefulWidget {
  const PostDetailScreen({
    super.key,
    required this.postId,
    this.initial,
    this.focusCommentId,
  });

  final int postId;
  final Map<String, dynamic>? initial;
  final int? focusCommentId;

  @override
  State<PostDetailScreen> createState() => _PostDetailScreenState();
}

class _PostDetailScreenState extends State<PostDetailScreen> {
  final _comment = TextEditingController();
  Map<String, dynamic>? _post;
  List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  bool _saved = false;
  final GlobalKey _focusKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _post = widget.initial;
    _load();
    _loadSaved();
  }

  @override
  void dispose() {
    _comment.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(() => _saved = (prefs.getStringList('saved_posts') ?? const [])
        .contains('${widget.postId}'));
  }

  Future<void> _toggleSaved() async {
    final prefs = await SharedPreferences.getInstance();
    final saved = {...(prefs.getStringList('saved_posts') ?? const <String>[])};
    if (_saved) {
      saved.remove('${widget.postId}');
    } else {
      saved.add('${widget.postId}');
    }
    await prefs.setStringList('saved_posts', saved.toList());
    if (mounted) setState(() => _saved = !_saved);
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final results = await Future.wait([
        api.get('posts/${widget.postId}'),
        api.get('posts/${widget.postId}/comments'),
      ]);
      if (!mounted) return;
      final postData = results[0];
      final commentData = results[1];
      setState(() {
        if (postData is Map && postData['post'] is Map) {
          final loaded = Map<String, dynamic>.from(postData['post'] as Map);
          final previous = _post;
          if (previous != null) {
            for (final key in ['feed_source', 'distance_m']) {
              if (previous[key] != null) loaded[key] = previous[key];
            }
          }
          _post = loaded;
        }
        _comments = commentData is Map && commentData['data'] is List
            ? (commentData['data'] as List)
                .whereType<Map>()
                .map((item) => Map<String, dynamic>.from(item))
                .toList()
            : [];
      });
      if (widget.focusCommentId != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          final target = _focusKey.currentContext;
          if (target != null) {
            Scrollable.ensureVisible(
              target,
              duration: const Duration(milliseconds: 250),
              alignment: 0.3,
            );
          }
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  bool get _isOwner {
    final post = _post;
    if (post == null || post['account'] is! Map) return false;
    final accountId = (post['account'] as Map)['account_id'];
    return context.read<AuthStore>().accounts.any(
          (account) => account['account_id'] == accountId,
        );
  }

  Future<void> _toggleLike() async {
    final post = _post;
    if (post == null) return;
    final api = context.read<AuthStore>().api;
    try {
      final liked = post['liked'] == true;
      final data = liked
          ? await api.delete('posts/${widget.postId}/like')
          : await api.post('posts/${widget.postId}/like');
      if (!mounted) return;
      setState(() {
        post['liked'] = data['liked'] == true;
        post['like_count'] = data['like_count'] ?? post['like_count'];
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _editPost() async {
    final post = _post;
    if (post == null) return;
    final controller = TextEditingController(text: '${post['caption'] ?? ''}');
    final caption = await showDialog<String>(
      context: context,
      builder: (context) => AppAlertDialog(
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
    if (caption == null) return;
    try {
      final data = await context
          .read<AuthStore>()
          .api
          .patch('posts/${widget.postId}', {'caption': caption});
      if (!mounted) return;
      setState(() {
        if (data['post'] is Map) {
          _post = Map<String, dynamic>.from(data['post'] as Map);
        }
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _boostPost() async {
    final days = TextEditingController(text: '1');
    final budget = TextEditingController(text: '5000');
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Promosikan (boost)')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: days,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: UiText.t(dialogContext, 'Durasi (hari)'),
                isDense: true,
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: budget,
              keyboardType: TextInputType.number,
              decoration: InputDecoration(
                labelText: UiText.t(dialogContext, 'Anggaran (Rp)'),
                helperText: UiText.t(dialogContext, 'Anggaran boost minimal Rp5.000.'),
                isDense: true,
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    final d = int.tryParse(days.text.trim()) ?? 1;
    final b = double.tryParse(budget.text.trim()) ?? 0;
    await Future<void>.delayed(const Duration(milliseconds: 300));
    days.dispose();
    budget.dispose();
    if (ok != true || !mounted) return;
    if (b < 5000) {
      showErrorSnack(context, UiText.t(context, 'Anggaran boost minimal Rp5.000.'));
      return;
    }
    try {
      await context
          .read<AuthStore>()
          .api
          .post('posts/${widget.postId}/boost', {'days': d, 'budget': b});
      await _load();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Post berhasil di-boost.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deletePost() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AppAlertDialog(
        title: Text(UiText.t(context, 'Hapus post?')),
        content: Text(
          UiText.t(context, 'Post akan dihapus dari feed dan profil.'),
        ),
        actions: [
          TextButton(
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
    if (confirmed != true) return;
    try {
      await context.read<AuthStore>().api.delete('posts/${widget.postId}');
      if (!mounted) return;
      Navigator.of(context)
          .pop({'action': 'deleted', 'post_id': widget.postId});
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sendComment() async {
    final text = _comment.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('posts/${widget.postId}/comments', {'body': text});
      _comment.clear();
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _deleteComment(Map<String, dynamic> comment) async {
    try {
      await context
          .read<AuthStore>()
          .api
          .delete('comments/${comment['comment_id']}');
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sharePost(
      Map<String, dynamic> post, Map<String, dynamic> account) async {
    final caption = '${post['caption'] ?? ''}'.trim();
    final handle = '${account['handle'] ?? ''}';
    final parts = <String>[
      if (caption.isNotEmpty) caption,
      if (handle.isNotEmpty) '@$handle',
      'ByDerr',
    ];
    await Share.share(parts.join('\n'));
  }

  Future<void> _reportPost() async {
    final reason = await showDialog<String>(
      context: context,
      builder: (dialogContext) => SimpleDialog(
        titlePadding: const EdgeInsets.fromLTRB(20, 14, 20, 4),
        contentPadding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
        title: Text(UiText.t(dialogContext, 'Laporkan post')),
        children: [
          for (final entry in <String, String>{
            'spam': UiText.t(dialogContext, 'Spam'),
            'abuse': UiText.t(dialogContext, 'Pelecehan'),
            'fraud': UiText.t(dialogContext, 'Penipuan'),
            'inappropriate': UiText.t(dialogContext, 'Tidak pantas'),
            'other': UiText.t(dialogContext, 'Lainnya'),
          }.entries)
            SimpleDialogOption(
              padding:
                  const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              onPressed: () => Navigator.of(dialogContext).pop(entry.key),
              child: Text(entry.value),
            ),
        ],
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
        'posts/${widget.postId}/report',
        {'category': reason},
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Laporan terkirim.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    if (_loading && post == null) {
      return const Scaffold(
        body: Center(child: CircularProgressIndicator()),
      );
    }
    if (post == null) {
      return Scaffold(
        appBar: AppBar(title: Text(UiText.t(context, 'Post'))),
        body: Center(child: Text(UiText.t(context, 'Post tidak ditemukan'))),
      );
    }
    final account = post['account'] is Map
        ? Map<String, dynamic>.from(post['account'] as Map)
        : <String, dynamic>{};
    final media = post['media'] is List ? post['media'] as List : const [];
    final distance = formatDistance(post['distance_m']);
    final token = context.read<AuthStore>().api.accessToken;
    final headers = token == null
        ? null
        : <String, String>{'Authorization': 'Bearer $token'};
    final myUserId = context.read<AuthStore>().user?['user_id'];
    final metaLine = <String>[
      '@${account['handle'] ?? ''}',
      if (distance.isNotEmpty) UiText.t(context, '{0} dari kamu', [distance]),
      timeAgo(post['created_at']),
    ].join(' · ');
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Post')),
        actions: [
          IconButton(
            onPressed: _toggleSaved,
            icon: Icon(_saved ? Icons.bookmark : Icons.bookmark_border),
            tooltip: UiText.t(context, _saved ? 'Disimpan' : 'Simpan'),
          ),
          IconButton(
            onPressed: () => _sharePost(post, account),
            icon: const Icon(Icons.share_outlined),
            tooltip: UiText.t(context, 'Bagikan'),
          ),
          if (!_isOwner)
            IconButton(
              onPressed: _reportPost,
              icon: const Icon(Icons.flag_outlined),
              tooltip: UiText.t(context, 'Laporkan post'),
            ),
          if (_isOwner)
            PopupMenuButton<String>(
              onSelected: (value) {
                if (value == 'edit') _editPost();
                if (value == 'delete') _deletePost();
                if (value == 'boost') _boostPost();
              },
              itemBuilder: (context) => [
                PopupMenuItem(
                  value: 'edit',
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      const Icon(Icons.edit_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(UiText.t(context, 'Edit caption')),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'delete',
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      const Icon(Icons.delete_outline, size: 18),
                      const SizedBox(width: 10),
                      Text(UiText.t(context, 'Hapus post')),
                    ],
                  ),
                ),
                PopupMenuItem(
                  value: 'boost',
                  height: 40,
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(
                    children: [
                      const Icon(Icons.campaign_outlined, size: 18),
                      const SizedBox(width: 10),
                      Text(UiText.t(context, 'Promosikan (boost)')),
                    ],
                  ),
                ),
              ],
            ),
        ],
      ),
      body: Column(
        children: [
          Expanded(
            child: ListView(
              padding: const EdgeInsets.fromLTRB(12, 8, 12, 12),
              children: [
                GestureDetector(
                  onTap: account['account_id'] is int
                      ? () => openAccountProfile(
                            context,
                            account['account_id'] as int,
                            initialName: '${account['display_name'] ?? ''}',
                          )
                      : null,
                  behavior: HitTestBehavior.opaque,
                  child: Row(
                    children: [
                      AccountAvatar(
                        account: account,
                        radius: 17,
                        token: token,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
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
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                if (account['verified'] == true) ...[
                                  const SizedBox(width: 4),
                                  Icon(
                                    Icons.verified,
                                    size: 14,
                                    color: context.sekitar.success,
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              metaLine,
                              style: Theme.of(context).textTheme.labelSmall,
                            ),
                            if (post['is_promo'] == true)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                          horizontal: 6, vertical: 1),
                                      decoration: BoxDecoration(
                                        color: context.sekitar.warningBright,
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
                                          style: TextStyle(
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                            color: context.sekitar.warning,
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
                    ],
                  ),
                ),
                if ('${post['caption'] ?? ''}'.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  Text('${post['caption']}'),
                ],
                if (media.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(12),
                    child: '${media.first['mime'] ?? ''}'.startsWith('video/')
                        ? ReelFilterWrap(
                            filter: '${post['filter'] ?? 'none'}',
                            child: VideoAttachment(
                              url: AppConfig.absoluteUrl(
                                  '${media.first['url'] ?? ''}'),
                              headers: headers,
                              fit: BoxFit.contain,
                            ),
                          )
                        : AspectRatio(
                            aspectRatio: 4 / 3,
                            child: AppNetworkImage(
                              url: AppConfig.absoluteUrl(
                                  '${media.first['url'] ?? ''}'),
                              headers: headers,
                              fit: BoxFit.cover,
                              lowQuality: true,
                              thumbnailWidth: 720,
                            ),
                          ),
                  ),
                ],
                const SizedBox(height: 4),
                Row(
                  children: [
                    IconButton(
                      visualDensity: VisualDensity.compact,
                      onPressed: _toggleLike,
                      icon: Icon(
                        post['liked'] == true
                            ? Icons.favorite
                            : Icons.favorite_border,
                        size: 20,
                        color: post['liked'] == true ? context.sekitar.danger : null,
                      ),
                    ),
                    Text('${post['like_count'] ?? 0}'),
                    const SizedBox(width: 14),
                    const Icon(Icons.mode_comment_outlined, size: 19),
                    const SizedBox(width: 4),
                    Text('${post['comment_count'] ?? 0}'),
                  ],
                ),
                const Divider(height: 16),
                Text(UiText.t(context, 'Komentar'),
                    style: Theme.of(context)
                        .textTheme
                        .titleSmall
                        ?.copyWith(fontWeight: FontWeight.w700)),
                const SizedBox(height: 4),
                if (_comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(UiText.t(context, 'Belum ada komentar')),
                    ),
                  )
                else
                  for (final comment in _comments)
                    Container(
                      key: comment['comment_id'] == widget.focusCommentId
                          ? _focusKey
                          : null,
                      color: comment['comment_id'] == widget.focusCommentId
                          ? Theme.of(context)
                              .colorScheme
                              .primary
                              .withValues(alpha: 0.08)
                          : null,
                      child: ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        onTap: comment['account_id'] is int
                            ? () => openAccountProfile(
                                  context,
                                  comment['account_id'] as int,
                                  initialName:
                                      '${comment['display_name'] ?? ''}',
                                )
                            : null,
                        leading: AccountAvatar(
                          account: {
                            'avatar_media_id': comment['avatar_media_id'],
                          },
                          radius: 15,
                          token: token,
                        ),
                        title: Text(
                          '${comment['display_name'] ?? ''}',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text('${comment['body'] ?? ''}',
                                style: const TextStyle(fontSize: 13)),
                            const SizedBox(height: 1),
                            Text(
                              timeAgo(comment['created_at']),
                              style: Theme.of(context)
                                  .textTheme
                                  .labelSmall
                                  ?.copyWith(
                                    color: Theme.of(context)
                                        .colorScheme
                                        .onSurfaceVariant,
                                  ),
                            ),
                          ],
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              comment['liked'] == true
                                  ? Icons.favorite
                                  : Icons.favorite_border,
                              size: 16,
                              color: comment['liked'] == true
                                  ? context.sekitar.danger
                                  : Theme.of(context)
                                      .colorScheme
                                      .onSurfaceVariant,
                            ),
                            if ((comment['like_count'] as int? ?? 0) > 0)
                              Padding(
                                padding: const EdgeInsets.only(left: 2),
                                child: Text(
                                  '${comment['like_count']}',
                                  style: const TextStyle(fontSize: 10),
                                ),
                              ),
                            if (comment['user_id'] == myUserId)
                              PopupMenuButton<String>(
                                iconSize: 17,
                                onSelected: (_) => _deleteComment(comment),
                                itemBuilder: (_) => [
                                  PopupMenuItem(
                                    value: 'delete',
                                    height: 40,
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 12),
                                    child: Text(
                                        UiText.t(context, 'Hapus komentar')),
                                  ),
                                ],
                              ),
                          ],
                        ),
                      ),
                    ),
              ],
            ),
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 4, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _comment,
                      decoration: InputDecoration(
                        hintText: UiText.t(context, 'Tulis komentar…'),
                        contentPadding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 10,
                        ),
                      ),
                      onSubmitted: (_) => _sendComment(),
                    ),
                  ),
                  const SizedBox(width: 6),
                  IconButton.filled(
                    onPressed: _sending ? null : _sendComment,
                    icon: _sending
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.send, size: 19),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
