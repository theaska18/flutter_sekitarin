import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_avatar.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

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
      final data = await context
          .read<AuthStore>()
          .api
          .get('posts/${widget.post['post_id']}/comments');
      if (!mounted) return;
      setState(() {
        _error = null;
        _comments
          ..clear()
          ..addAll(data is Map && data['data'] is List
              ? (data['data'] as List)
                  .whereType<Map>()
                  .map((item) => Map<String, dynamic>.from(item))
              : const <Map<String, dynamic>>[]);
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
      await context.read<AuthStore>().api.post(
        'posts/${widget.post['post_id']}/comments',
        {
          'body': text,
          if (_replyTo != null) 'parent_comment_id': _replyTo!['comment_id'],
        },
      );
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
    final roots =
        _comments.where((c) => c['parent_comment_id'] == null).toList();
    final widgets = <Widget>[];
    for (final root in roots) {
      widgets.add(_commentTile(context, root));
      final rootId = root['comment_id'];
      final replies = _comments
          .where((c) => c['parent_comment_id'] == rootId)
          .toList()
        ..sort((a, b) => (a['comment_id'] as int? ?? 0)
            .compareTo(b['comment_id'] as int? ?? 0));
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
    final mine =
        comment['user_id'] == context.read<AuthStore>().user?['user_id'];
    final accountId = comment['account_id'];
    return Padding(
      padding: EdgeInsets.only(left: isReply ? 42 : 0, bottom: 4),
      child: ListTile(
        contentPadding: EdgeInsets.zero,
        onTap: accountId is int
            ? () => openAccountProfile(
                  context,
                  accountId,
                  initialName: '${comment['display_name'] ?? ''}',
                )
            : null,
        leading: AccountAvatar(
          account: {'avatar_media_id': comment['avatar_media_id']},
          radius: isReply ? 13 : 16,
          token: context.read<AuthStore>().api.accessToken,
        ),
        title: Text(
          '${comment['display_name'] ?? ''}',
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text('${comment['body'] ?? ''}'),
            const SizedBox(height: 2),
            Text(
              timeAgo(comment['created_at']),
              style: Theme.of(context).textTheme.labelSmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            SizedBox(
              width: 44,
              height: 44,
              child: IconButton(
                padding: EdgeInsets.zero,
                constraints: const BoxConstraints(),
                tooltip: UiText.t(context, 'Balas'),
                iconSize: 18,
                icon: const Icon(Icons.reply),
                onPressed: () => setState(() => _replyTo = comment),
              ),
            ),
            Semantics(
              button: true,
              label: UiText.t(context, 'Suka'),
              child: InkWell(
                borderRadius: BorderRadius.circular(22),
                onTap: () => _toggleLike(comment),
                child: ConstrainedBox(
                  constraints:
                      const BoxConstraints(minWidth: 44, minHeight: 44),
                  child: Center(
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          comment['liked'] == true
                              ? Icons.favorite
                              : Icons.favorite_border,
                          size: 18,
                          color: comment['liked'] == true
                              ? context.sekitar.danger
                              : Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                        if ((comment['like_count'] as int? ?? 0) > 0) ...[
                          const SizedBox(width: 3),
                          Text(
                            '${comment['like_count']}',
                            style: const TextStyle(fontSize: 11.5),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
            if (mine)
              PopupMenuButton<String>(
                iconSize: 18,
                padding: EdgeInsets.zero,
                onSelected: (_) => _confirmDeleteComment(comment),
                itemBuilder: (_) => [
                  PopupMenuItem(
                    height: 40,
                    padding: const EdgeInsets.symmetric(horizontal: 12),
                    value: 'delete',
                    child: Text(UiText.t(context, 'Hapus komentar')),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _confirmDeleteComment(Map<String, dynamic> comment) async {
    final id = comment['comment_id'];
    if (id is! int) return;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Hapus komentar?')),
        content: Text(
          UiText.t(dialogContext, 'Komentar ini akan dihapus permanen.'),
        ),
        actions: [
          TextButton(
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
      comment['like_count'] =
          wasLiked ? (previousCount > 0 ? previousCount - 1 : 0) : previousCount + 1;
    });
    try {
      final data =
          await context.read<AuthStore>().api.post('comments/$id/like');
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
    final scheme = Theme.of(context).colorScheme;
    return SizedBox(
      height: 190,
      child: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 34, color: scheme.onSurfaceVariant),
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: TextStyle(fontSize: 13, color: scheme.onSurfaceVariant),
              ),
              if (actionLabel != null && onAction != null) ...[
                const SizedBox(height: 12),
                FilledButton.icon(
                  onPressed: onAction,
                  style: FilledButton.styleFrom(
                    minimumSize: const Size(0, 44),
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                  ),
                  icon: const Icon(Icons.refresh_rounded, size: 18),
                  label: Text(actionLabel),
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
    final bottom = MediaQuery.viewInsetsOf(context).bottom;
    final available = MediaQuery.sizeOf(context).height - bottom;
    final count = _comments.length;
    return Padding(
      padding: EdgeInsets.only(bottom: bottom),
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: available * 0.88),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
              child: Text(
                !_loading && _error == null && count > 0
                    ? '${UiText.t(context, 'Komentar')} · $count'
                    : UiText.t(context, 'Komentar'),
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
            Flexible(
              child: _loading
                  ? const SizedBox(
                      height: 190,
                      child: Center(child: CircularProgressIndicator()),
                    )
                  : _error != null
                      ? _stateMessage(
                          context,
                          icon: Icons.cloud_off_outlined,
                          message: _error!,
                          actionLabel: UiText.t(context, 'Coba lagi'),
                          onAction: _retry,
                        )
                      : _comments.isEmpty
                          ? _stateMessage(
                              context,
                              icon: Icons.chat_bubble_outline,
                              message: UiText.t(context, 'Belum ada komentar'),
                            )
                          : RefreshIndicator(
                              onRefresh: _load,
                              child: ListView(
                                shrinkWrap: true,
                                physics:
                                    const AlwaysScrollableScrollPhysics(),
                                padding:
                                    const EdgeInsets.symmetric(horizontal: 16),
                                children: _buildCommentList(context),
                              ),
                            ),
            ),
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(12, 6, 12, 10),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    if (_replyTo != null)
                      Container(
                        margin: const EdgeInsets.only(bottom: 6),
                        padding: const EdgeInsets.only(left: 10),
                        constraints: const BoxConstraints(minHeight: 44),
                        decoration: BoxDecoration(
                          color: Theme.of(context)
                              .colorScheme
                              .surfaceContainerHighest
                              .withValues(alpha: 0.6),
                          borderRadius: BorderRadius.circular(10),
                          border: Border(
                            left: BorderSide(
                              color: Theme.of(context).colorScheme.primary,
                              width: 2,
                            ),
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
                                      color: Theme.of(context)
                                          .colorScheme
                                          .primary,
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
                            SizedBox(
                              width: 44,
                              height: 44,
                              child: IconButton(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                iconSize: 18,
                                tooltip: UiText.t(context, 'Batal balas'),
                                icon: const Icon(Icons.close),
                                onPressed: () =>
                                    setState(() => _replyTo = null),
                              ),
                            ),
                          ],
                        ),
                      ),
                    Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _controller,
                            enabled: !_sending,
                            textInputAction: TextInputAction.send,
                            decoration: InputDecoration(
                              hintText: _replyTo == null
                                  ? UiText.t(context, 'Tulis komentar…')
                                  : UiText.t(context, 'Balas {0}…',
                                      ['${_replyTo!['display_name'] ?? ''}']),
                            ),
                            onSubmitted: (_) => _send(),
                          ),
                        ),
                        const SizedBox(width: 8),
                        ValueListenableBuilder<TextEditingValue>(
                          valueListenable: _controller,
                          builder: (context, value, _) {
                            final scheme = Theme.of(context).colorScheme;
                            final canSend =
                                value.text.trim().isNotEmpty && !_sending;
                            return SizedBox(
                              width: 44,
                              height: 44,
                              child: IconButton.filled(
                                padding: EdgeInsets.zero,
                                constraints: const BoxConstraints(),
                                style: IconButton.styleFrom(
                                  disabledBackgroundColor:
                                      scheme.surfaceContainerHighest,
                                  disabledForegroundColor: scheme.onSurfaceVariant
                                      .withValues(alpha: 0.5),
                                ),
                                onPressed: canSend ? _send : null,
                                icon: _sending
                                    ? const SizedBox(
                                        width: 16,
                                        height: 16,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.send),
                              ),
                            );
                          },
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
    );
  }
}
