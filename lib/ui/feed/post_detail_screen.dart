import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_menu.dart';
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
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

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
  final FocusNode _commentFocus = FocusNode();
  final FlyoutController _menu = FlyoutController();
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
    _menu.dispose();
    _commentFocus.dispose();
    _comment.dispose();
    super.dispose();
  }

  Future<void> _loadSaved() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    setState(
      () => _saved = (prefs.getStringList('saved_posts') ?? const []).contains(
        '${widget.postId}',
      ),
    );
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
    if (!mounted || caption == null) return;
    try {
      final data = await context.read<AuthStore>().api.patch(
        'posts/${widget.postId}',
        {'caption': caption},
      );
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
    final ok = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Promosikan (boost)')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              UiText.t(dialogContext, 'Durasi (hari)'),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 4),
            TextBox(controller: days, keyboardType: TextInputType.number),
            const SizedBox(height: 8),
            Text(
              UiText.t(dialogContext, 'Anggaran (Rp)'),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 4),
            TextBox(controller: budget, keyboardType: TextInputType.number),
            const SizedBox(height: 4),
            Text(
              UiText.t(dialogContext, 'Anggaran boost minimal Rp5.000.'),
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
        actions: [
          Button(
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
      showErrorSnack(
        context,
        UiText.t(context, 'Anggaran boost minimal Rp5.000.'),
      );
      return;
    }
    try {
      await context.read<AuthStore>().api.post('posts/${widget.postId}/boost', {
        'days': d,
        'budget': b,
      });
      await _load();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Post berhasil di-boost.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deletePost() async {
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
      await context.read<AuthStore>().api.delete('posts/${widget.postId}');
      if (!mounted) return;
      Navigator.of(
        context,
      ).pop({'action': 'deleted', 'post_id': widget.postId});
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sendComment() async {
    final text = _comment.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context.read<AuthStore>().api.post(
        'posts/${widget.postId}/comments',
        {'body': text},
      );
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
      await context.read<AuthStore>().api.delete(
        'comments/${comment['comment_id']}',
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sharePost(
    Map<String, dynamic> post,
    Map<String, dynamic> account,
  ) async {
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
                contentPadding: const EdgeInsetsDirectional.only(
                  start: 8,
                  end: 8,
                ),
                title: Text(entry.value, style: const TextStyle(fontSize: 13)),
                onPressed: () => Navigator.of(dialogContext).pop(entry.key),
              ),
          ],
        ),
      ),
    );
    if (reason == null || !mounted) return;
    try {
      await context.read<AuthStore>().api.post(
        'posts/${widget.postId}/report',
        {'category': reason},
      );
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Laporan terkirim.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  void _openMenu(BuildContext buttonContext) {
    _menu.showFlyout<void>(
      placementMode: FlyoutPlacementMode.bottomRight,
      builder: (flyoutContext) => appMenuFlyout(
        items: [
          MenuFlyoutItem(
            leading: const Icon(FluentIcons.edit, size: 16),
            text: Text(UiText.t(context, 'Edit caption')),
            onPressed: _editPost,
          ),
          MenuFlyoutItem(
            leading: const Icon(FluentIcons.delete, size: 16),
            text: Text(UiText.t(context, 'Hapus post')),
            onPressed: _deletePost,
          ),
          MenuFlyoutItem(
            leading: const Icon(FluentIcons.megaphone, size: 16),
            text: Text(UiText.t(context, 'Promosikan (boost)')),
            onPressed: _boostPost,
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final post = _post;
    final backButton = Tooltip(
      message: FluentLocalizations.of(context).backButtonTooltip,
      child: IconButton(
        icon: const Icon(FluentIcons.back, size: 18),
        onPressed: () => Navigator.of(context).maybePop(),
      ),
    );
    if (_loading && post == null) {
      return AppScaffold(
        appBar: AppBar(
          leading: backButton,
          title: Text(
            UiText.t(context, 'Post'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: const Center(child: ProgressRing()),
      );
    }
    if (post == null) {
      final theme = FluentTheme.of(context);
      return AppScaffold(
        appBar: AppBar(
          leading: backButton,
          title: Text(
            UiText.t(context, 'Post'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
          ),
        ),
        body: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                ExcludeSemantics(
                  child: Icon(
                    FluentIcons.articles,
                    size: 36,
                    color: theme.resources.textFillColorSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                Text(
                  UiText.t(context, 'Post tidak ditemukan'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 13,
                    color: theme.resources.textFillColorSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final accent = theme.accentColor.defaultBrushFor(theme.brightness);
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
    return AppScaffold(
      appBar: AppBar(
        leading: backButton,
        title: Text(
          UiText.t(context, 'Post'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, _saved ? 'Disimpan' : 'Simpan'),
            child: IconButton(
              onPressed: _toggleSaved,
              icon: Icon(
                _saved
                    ? FluentIcons.single_bookmark_solid
                    : FluentIcons.single_bookmark,
                size: 18,
              ),
            ),
          ),
          Tooltip(
            message: UiText.t(context, 'Bagikan'),
            child: IconButton(
              onPressed: () => _sharePost(post, account),
              icon: const Icon(FluentIcons.share, size: 18),
            ),
          ),
          if (!_isOwner)
            Tooltip(
              message: UiText.t(context, 'Laporkan post'),
              child: IconButton(
                onPressed: _reportPost,
                icon: const Icon(FluentIcons.flag, size: 17),
              ),
            ),
          if (_isOwner)
            FlyoutTarget(
              controller: _menu,
              child: Tooltip(
                message: UiText.t(context, 'Aksi post'),
                child: IconButton(
                  onPressed: () => _openMenu(context),
                  icon: const Icon(FluentIcons.more, size: 18),
                ),
              ),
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
                      AccountAvatar(account: account, radius: 17, token: token),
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
                                    FluentIcons.check_mark,
                                    size: 14,
                                    color: context.sekitar.success,
                                  ),
                                ],
                              ],
                            ),
                            Text(
                              metaLine,
                              style: TextStyle(fontSize: 11, color: muted),
                            ),
                            if (post['is_promo'] == true)
                              Padding(
                                padding: const EdgeInsets.only(top: 4),
                                child: Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 1,
                                      ),
                                      decoration: BoxDecoration(
                                        color: context.sekitar.warningBright,
                                        borderRadius: BorderRadius.circular(4),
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
                  Text(
                    '${post['caption']}',
                    style: const TextStyle(fontSize: 13.5, height: 1.35),
                  ),
                ],
                if (media.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: '${media.first['mime'] ?? ''}'.startsWith('video/')
                        ? ReelFilterWrap(
                            filter: '${post['filter'] ?? 'none'}',
                            child: VideoAttachment(
                              url: AppConfig.absoluteUrl(
                                '${media.first['url'] ?? ''}',
                              ),
                              headers: headers,
                              fit: BoxFit.contain,
                            ),
                          )
                        : AspectRatio(
                            aspectRatio: 4 / 3,
                            child: AppNetworkImage(
                              url: AppConfig.absoluteUrl(
                                '${media.first['url'] ?? ''}',
                              ),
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
                    Tooltip(
                      message: UiText.t(context, 'Suka'),
                      child: IconButton(
                        icon: Icon(
                          post['liked'] == true
                              ? FluentIcons.heart_fill
                              : FluentIcons.heart,
                          size: 19,
                          color: post['liked'] == true
                              ? context.sekitar.danger
                              : null,
                        ),
                        onPressed: _toggleLike,
                      ),
                    ),
                    Text(
                      '${post['like_count'] ?? 0}',
                      style: const TextStyle(fontSize: 12.5),
                    ),
                    const SizedBox(width: 8),
                    Tooltip(
                      message: UiText.t(context, 'Komentar'),
                      child: HoverButton(
                        onPressed: () => _commentFocus.requestFocus(),
                        builder: (context, states) => ConstrainedBox(
                          constraints: const BoxConstraints(
                            minWidth: 44,
                            minHeight: 44,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              const Icon(FluentIcons.comment, size: 18),
                              const SizedBox(width: 4),
                              Text(
                                '${post['comment_count'] ?? 0}',
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Container(
                    height: 0.5,
                    color: theme.resources.dividerStrokeColorDefault,
                  ),
                ),
                Text(
                  UiText.t(context, 'Komentar'),
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                if (_comments.isEmpty)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 20),
                    child: Center(
                      child: Text(
                        UiText.t(context, 'Belum ada komentar'),
                        style: TextStyle(fontSize: 12.5, color: muted),
                      ),
                    ),
                  )
                else
                  for (final comment in _comments)
                    Container(
                      key: comment['comment_id'] == widget.focusCommentId
                          ? _focusKey
                          : null,
                      margin: const EdgeInsets.only(bottom: 2),
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 6,
                      ),
                      decoration: BoxDecoration(
                        color: comment['comment_id'] == widget.focusCommentId
                            ? accent.withValues(alpha: 0.08)
                            : null,
                        borderRadius: BorderRadius.circular(4),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          GestureDetector(
                            onTap: comment['account_id'] is int
                                ? () => openAccountProfile(
                                    context,
                                    comment['account_id'] as int,
                                    initialName:
                                        '${comment['display_name'] ?? ''}',
                                  )
                                : null,
                            behavior: HitTestBehavior.opaque,
                            child: AccountAvatar(
                              account: {
                                'avatar_media_id': comment['avatar_media_id'],
                              },
                              radius: 14,
                              token: token,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Expanded(
                                      child: GestureDetector(
                                        onTap: comment['account_id'] is int
                                            ? () => openAccountProfile(
                                                context,
                                                comment['account_id'] as int,
                                                initialName:
                                                    '${comment['display_name'] ?? ''}',
                                              )
                                            : null,
                                        behavior: HitTestBehavior.opaque,
                                        child: Text(
                                          '${comment['display_name'] ?? ''}',
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: const TextStyle(
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                          ),
                                        ),
                                      ),
                                    ),
                                    const SizedBox(width: 6),
                                    Text(
                                      timeAgo(comment['created_at']),
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: muted,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      comment['liked'] == true
                                          ? FluentIcons.heart_fill
                                          : FluentIcons.heart,
                                      size: 14,
                                      color: comment['liked'] == true
                                          ? context.sekitar.danger
                                          : muted,
                                    ),
                                    if ((comment['like_count'] as int? ?? 0) >
                                        0)
                                      Padding(
                                        padding: const EdgeInsets.only(left: 2),
                                        child: Text(
                                          '${comment['like_count']}',
                                          style: const TextStyle(fontSize: 10),
                                        ),
                                      ),
                                    if (comment['user_id'] == myUserId)
                                      Tooltip(
                                        message: UiText.t(
                                          context,
                                          'Hapus komentar',
                                        ),
                                        child: HoverButton(
                                          onPressed: () =>
                                              _deleteComment(comment),
                                          builder: (context, states) =>
                                              const SizedBox(
                                                width: 28,
                                                height: 28,
                                                child: Icon(
                                                  FluentIcons.delete,
                                                  size: 15,
                                                ),
                                              ),
                                        ),
                                      ),
                                  ],
                                ),
                                const SizedBox(height: 1),
                                Text(
                                  '${comment['body'] ?? ''}',
                                  style: const TextStyle(
                                    fontSize: 13,
                                    height: 1.3,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
              ],
            ),
          ),
          Container(
            height: 0.5,
            color: theme.resources.dividerStrokeColorDefault,
          ),
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(10, 8, 10, 8),
              child: Row(
                children: [
                  Expanded(
                    child: TextBox(
                      controller: _comment,
                      focusNode: _commentFocus,
                      placeholder: UiText.t(context, 'Tulis komentar…'),
                      onSubmitted: (_) => _sendComment(),
                    ),
                  ),
                  const SizedBox(width: 8),
                  ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _comment,
                    builder: (context, value, _) {
                      final canSend = value.text.trim().isNotEmpty && !_sending;
                      return SizedBox(
                        width: 40,
                        height: 40,
                        child: IconButton(
                          onPressed: canSend ? _sendComment : null,
                          style: ButtonStyle(
                            backgroundColor: WidgetStatePropertyAll(
                              canSend
                                  ? accent
                                  : theme.resources.controlFillColorDisabled,
                            ),
                            foregroundColor: WidgetStatePropertyAll(
                              canSend
                                  ? theme.resources.textOnAccentFillColorPrimary
                                  : muted.withValues(alpha: 0.5),
                            ),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(4),
                              ),
                            ),
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.zero,
                            ),
                          ),
                          icon: _sending
                              ? const SizedBox(
                                  width: 18,
                                  height: 18,
                                  child: ProgressRing(strokeWidth: 2),
                                )
                              : const Icon(FluentIcons.send, size: 17),
                        ),
                      );
                    },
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
