import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/services.dart' show TextInputAction;
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import '../widgets/fluent/app_dialogs.dart';

class CommentsSheet extends StatefulWidget {
  const CommentsSheet({super.key, required this.post});

  final Map<String, dynamic> post;

  @override
  State<CommentsSheet> createState() => _CommentsSheetState();
}

class _CommentsSheetState extends State<CommentsSheet> {
  final _controller = TextEditingController();
  final List<Map<String, dynamic>> _comments = [];
  bool _loading = true;
  bool _sending = false;
  String? _error;
  Map<String, dynamic>? _replyTo;
  final Set<int> _likeBusy = <int>{};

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

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'posts/${widget.post['post_id']}/comments',
      );
      if (!mounted) return;
      setState(() {
        _error = null;
        _comments
          ..clear()
          ..addAll(
            data is Map && data['data'] is List
                ? (data['data'] as List).whereType<Map>().map(
                    (item) => Map<String, dynamic>.from(item),
                  )
                : const <Map<String, dynamic>>[],
          );
      });
    } catch (error) {
      if (mounted) {
        setState(() => _error = apiErrorMessage(context, error));
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _retry() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _error = null;
    });
    await _load();
  }

  Future<void> _send() async {
    final text = _controller.text.trim();
    if (text.isEmpty || _sending) return;
    setState(() => _sending = true);
    try {
      await context
          .read<AuthStore>()
          .api
          .post('posts/${widget.post['post_id']}/comments', {
            'body': text,
            if (_replyTo != null) 'parent_comment_id': _replyTo!['comment_id'],
          });
      _controller.clear();
      setState(() => _replyTo = null);
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  List<Widget> _buildCommentList(BuildContext context) {
    final roots = _comments
        .where((c) => c['parent_comment_id'] == null)
        .toList();
    final widgets = <Widget>[];
    for (final root in roots) {
      widgets.add(_commentTile(context, root));
      final rootId = root['comment_id'];
      final replies =
          _comments.where((c) => c['parent_comment_id'] == rootId).toList()
            ..sort(
              (a, b) => (a['comment_id'] as int? ?? 0).compareTo(
                b['comment_id'] as int? ?? 0,
              ),
            );
      for (final reply in replies) {
        widgets.add(_commentTile(context, reply, isReply: true));
      }
    }
    return widgets;
  }

  Widget _commentTile(
    BuildContext context,
    Map<String, dynamic> comment, {
    bool isReply = false,
  }) {
    final auth = context.read<AuthStore>();
    final mine = comment['user_id'] == auth.user?['user_id'];
    final accountId = comment['account_id'];
    final theme = FluentTheme.of(context);
    final palette = context.sekitar;
    final muted = theme.resources.textFillColorSecondary;
    final liked = comment['liked'] == true;
    final likeCount = comment['like_count'] as int? ?? 0;
    void openProfile() {
      if (accountId is int) {
        openAccountProfile(
          context,
          accountId,
          initialName: '${comment['display_name'] ?? ''}',
        );
      }
    }

    return Padding(
      padding: EdgeInsetsDirectional.only(start: isReply ? 38 : 0, bottom: 10),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          GestureDetector(
            onTap: accountId is int ? openProfile : null,
            behavior: HitTestBehavior.opaque,
            child: AccountAvatar(
              account: {'avatar_media_id': comment['avatar_media_id']},
              radius: isReply ? 12 : 15,
              token: auth.api.accessToken,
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
                        onTap: accountId is int ? openProfile : null,
                        behavior: HitTestBehavior.opaque,
                        child: Text(
                          '${comment['display_name'] ?? ''}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      timeAgo(comment['created_at']),
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                    if (mine)
                      Tooltip(
                        message: UiText.t(context, 'Hapus komentar'),
                        child: _CompactIconButton(
                          icon: FluentIcons.delete,
                          onTap: () => _confirmDeleteComment(comment),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: 1),
                Text(
                  '${comment['body'] ?? ''}',
                  style: const TextStyle(fontSize: 13, height: 1.3),
                ),
                const SizedBox(height: 2),
                Row(
                  children: [
                    Semantics(
                      button: true,
                      label: UiText.t(context, 'Suka'),
                      child: Tooltip(
                        message: UiText.t(context, 'Suka'),
                        child: _CompactAction(
                          onTap: () => _toggleLike(comment),
                          icon: liked
                              ? FluentIcons.heart_fill
                              : FluentIcons.heart,
                          color: liked ? palette.danger : muted,
                          label: likeCount > 0 ? '$likeCount' : null,
                        ),
                      ),
                    ),
                    const SizedBox(width: 4),
                    Tooltip(
                      message: UiText.t(context, 'Balas'),
                      child: _CompactAction(
                        onTap: () => setState(() => _replyTo = comment),
                        icon: FluentIcons.reply,
                        color: muted,
                        label: UiText.t(context, 'Balas'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteComment(Map<String, dynamic> comment) async {
    final id = comment['comment_id'];
    if (id is! int) return;
    final confirmed = await showAppDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus komentar?')),
        content: Text(
          UiText.t(dialogContext, 'Komentar ini akan dihapus permanen.'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Hapus')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context.read<AuthStore>().api.delete('comments/$id');
      if (!mounted) return;
      if (_replyTo?['comment_id'] == id) {
        setState(() => _replyTo = null);
      }
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _toggleLike(Map<String, dynamic> comment) async {
    final id = comment['comment_id'];
    if (id is! int || _likeBusy.contains(id)) return;
    final wasLiked = comment['liked'] == true;
    final previousCount = (comment['like_count'] as num?)?.toInt() ?? 0;
    setState(() {
      _likeBusy.add(id);
      comment['liked'] = !wasLiked;
      comment['like_count'] = wasLiked
          ? (previousCount > 0 ? previousCount - 1 : 0)
          : previousCount + 1;
    });
    try {
      final data = await context.read<AuthStore>().api.post(
        'comments/$id/like',
      );
      if (!mounted) return;
      setState(() {
        comment['liked'] = data['liked'] == true;
        comment['like_count'] = data['like_count'] ?? 0;
      });
    } catch (error) {
      if (mounted) {
        setState(() {
          comment['liked'] = wasLiked;
          comment['like_count'] = previousCount;
        });
        showErrorSnack(context, error);
      }
    } finally {
      if (mounted) setState(() => _likeBusy.remove(id));
    }
  }

  Widget _stateMessage(
    BuildContext context, {
    required IconData icon,
    required String message,
    String? actionLabel,
    VoidCallback? onAction,
  }) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    return SizedBox(
      height: 132,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 28, color: muted),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: muted),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 12),
                SizedBox(
                  height: 32,
                  child: FilledButton(
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 12),
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                  ),
                  onPressed: onAction,
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(FluentIcons.refresh, size: 14),
                      const SizedBox(width: 5),
                      Text(
                        actionLabel,
                        style: const TextStyle(fontSize: 12),
                      ),
                    ],
                  ),
                ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.defaultBrushFor(theme.brightness);
    final muted = theme.resources.textFillColorSecondary;
    final available = MediaQuery.sizeOf(context).height;
    final count = _comments.length;
    return ConstrainedBox(
      constraints: BoxConstraints(maxHeight: available * 0.88),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(14, 8, 6, 6),
            child: Row(
              children: [
                Expanded(
                  child: Text(
                    !_loading && _error == null && count > 0
                        ? '${UiText.t(context, 'Komentar')} · $count'
                        : UiText.t(context, 'Komentar'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 15.5,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
                Tooltip(
                  message: UiText.t(context, 'Muat ulang'),
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: IconButton(
                      icon: const Icon(FluentIcons.refresh, size: 16),
                      onPressed: _loading ? null : _load,
                      style: ButtonStyle(
                        padding:
                            const WidgetStatePropertyAll(EdgeInsets.zero),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 2),
                Tooltip(
                  message: UiText.t(context, 'Tutup'),
                  child: SizedBox(
                    width: 34,
                    height: 34,
                    child: IconButton(
                      icon: const Icon(FluentIcons.cancel, size: 16),
                      onPressed: () => Navigator.of(context).maybePop(),
                      style: ButtonStyle(
                        padding:
                            const WidgetStatePropertyAll(EdgeInsets.zero),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
          Container(
            height: 0.5,
            color: theme.resources.dividerStrokeColorDefault,
          ),
          Flexible(
            child: _loading
                ? const SizedBox(
                    height: 190,
                    child: Center(child: ProgressRing()),
                  )
                : _error != null
                ? _stateMessage(
                    context,
                    icon: FluentIcons.cloud,
                    message: _error!,
                    actionLabel: UiText.t(context, 'Coba lagi'),
                    onAction: _retry,
                  )
                : _comments.isEmpty
                ? _stateMessage(
                    context,
                    icon: FluentIcons.chat,
                    message: UiText.t(context, 'Belum ada komentar'),
                  )
                : ListView(
                    shrinkWrap: true,
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 8),
                    children: _buildCommentList(context),
                  ),
          ),
          Container(
            height: 0.5,
            color: theme.resources.dividerStrokeColorDefault,
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (_replyTo != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 5),
                    padding: const EdgeInsetsDirectional.only(start: 9),
                    constraints: const BoxConstraints(minHeight: 34),
                    decoration: BoxDecoration(
                      color: Color.alphaBlend(
                        theme.resources.controlFillColorDefault,
                        theme.micaBackgroundColor,
                      ),
                      borderRadius: BorderRadius.circular(6),
                      border: BorderDirectional(
                        start: BorderSide(color: accent, width: 2),
                      ),
                    ),
                    child: Row(
                      children: [
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                '${_replyTo!['display_name'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 11.5,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                              Text(
                                '${_replyTo!['body'] ?? ''}',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontSize: 12,
                                  height: 1.2,
                                ),
                              ),
                            ],
                          ),
                        ),
                        Tooltip(
                          message: UiText.t(context, 'Batal balas'),
                          child: SizedBox(
                            width: 32,
                            height: 32,
                            child: IconButton(
                              icon: const Icon(FluentIcons.cancel, size: 15),
                              onPressed: () =>
                                  setState(() => _replyTo = null),
                              style: ButtonStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.zero,
                                ),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(8),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                Row(
                  children: [
                    Expanded(
                      child: SizedBox(
                        height: 36,
                        child: TextBox(
                          controller: _controller,
                          enabled: !_sending,
                          style: const TextStyle(fontSize: 12.5),
                          textInputAction: TextInputAction.send,
                          placeholder: _replyTo == null
                              ? UiText.t(context, 'Tulis komentar…')
                              : UiText.t(context, 'Balas {0}…', [
                                  '${_replyTo!['display_name'] ?? ''}',
                                ]),
                          onSubmitted: (_) => _send(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _controller,
                      builder: (context, value, _) {
                        final canSend =
                            value.text.trim().isNotEmpty && !_sending;
                        return SizedBox(
                          width: 36,
                          height: 36,
                          child: IconButton(
                            style: ButtonStyle(
                              backgroundColor: WidgetStatePropertyAll(
                                canSend
                                    ? accent
                                    : theme.resources.controlFillColorDisabled,
                              ),
                              foregroundColor: WidgetStatePropertyAll(
                                canSend
                                    ? theme
                                          .resources
                                          .textOnAccentFillColorPrimary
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
                            onPressed: canSend ? _send : null,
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
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _CompactAction extends StatelessWidget {
  const _CompactAction({
    required this.icon,
    required this.onTap,
    this.color,
    this.label,
  });

  final IconData icon;
  final VoidCallback onTap;
  final Color? color;
  final String? label;

  @override
  Widget build(BuildContext context) {
    final muted = FluentTheme.of(context).resources.textFillColorSecondary;
    final tint = color ?? muted;
    return HoverButton(
      onPressed: onTap,
      builder: (context, states) => ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 32, minWidth: 32),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 4),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: tint),
              if (label != null) ...[
                const SizedBox(width: 3),
                Text(
                  label!,
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: tint,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _CompactIconButton extends StatelessWidget {
  const _CompactIconButton({required this.icon, required this.onTap});

  final IconData icon;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final muted = FluentTheme.of(context).resources.textFillColorSecondary;
    return HoverButton(
      onPressed: onTap,
      builder: (context, states) => SizedBox(
        width: 32,
        height: 32,
        child: Icon(icon, size: 15, color: muted),
      ),
    );
  }
}
