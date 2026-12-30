import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../state/auth_store.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../feed/post_detail_screen.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> {
  List<Map<String, dynamic>> _items = [];
  bool _loading = true;
  StreamSubscription<Map<String, dynamic>>? _wsSub;

  @override
  void initState() {
    super.initState();
    _load();
    _wsSub = context.read<AuthStore>().ws.events.listen((event) {
      final name = '${event['event']}';
      if (name == 'notification.created' || name == 'reconnected') {
        if (mounted) _load();
      }
    });
  }

  @override
  void dispose() {
    _wsSub?.cancel();
    super.dispose();
  }

  Future<void> _load() async {
    final api = context.read<AuthStore>().api;
    try {
      final data = await api.get(
        'notifications',
        query: {'include_chat': 'false'},
      );
      if (!mounted) return;
      setState(() {
        _items = data is Map && data['data'] is List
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

  Future<void> _markAll() async {
    await context.read<AuthStore>().api.post('notifications/read-all');
    await _load();
    if (mounted) await context.read<AuthStore>().refresh();
  }

  Future<void> _open(Map<String, dynamic> item) async {
    if (item['read'] != true) {
      try {
        await context
            .read<AuthStore>()
            .api
            .post('notifications/${item['notification_id']}/read');
      } catch (_) {}
    }
    if (!mounted) return;
    final data = item['data'];
    if (data is Map && data['post_id'] is int) {
      final commentId = data['comment_id'];
      final navigator = Navigator.of(context);
      navigator.pop();
      await navigator.push(
        FluentPageRoute<void>(
          builder: (_) => PostDetailScreen(
            postId: data['post_id'] as int,
            focusCommentId: commentId is int ? commentId : null,
          ),
        ),
      );
      return;
    }
    if (data is Map && data['conversation_id'] != null) {
      Navigator.of(context).pop();
      return;
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = context.sekitar;
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Notifikasi'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Button(
            onPressed: _items.isEmpty ? null : _markAll,
            child: Text(UiText.t(context, 'Baca semua')),
          ),
        ],
      ),
      body: SafeArea(
        top: false,
        child: _loading
          ? const Center(child: ProgressRing())
          : _PullRefresh(
              onRefresh: _load,
              child: _items.isEmpty
                  ? ListView(
                      physics: const AlwaysScrollableScrollPhysics(),
                      children: [
                        const SizedBox(height: 120),
                        Center(
                          child: Text(
                            UiText.t(context, 'Belum ada notifikasi'),
                            style: TextStyle(color: muted),
                          ),
                        ),
                      ],
                    )
                  : ListView.separated(
                      physics: const AlwaysScrollableScrollPhysics(),
                      padding: const EdgeInsetsDirectional.fromSTEB(12, 12, 12, 28),
                      itemCount: _items.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final item = _items[index];
                        final unread = item['read'] != true;
                        return Card(
                          padding: EdgeInsets.zero,
                          child: ListTile(
                            onPressed: () => _open(item),
                            leading: Container(
                              width: 36,
                              height: 36,
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                shape: BoxShape.circle,
                                color: unread
                                    ? accent.withValues(alpha: 0.14)
                                    : muted.withValues(alpha: 0.14),
                              ),
                              child: Icon(FluentIcons.ringer,
                                  size: 19,
                                  color: unread
                                      ? accent
                                      : palette.muted),
                            ),
                            title: Text('${item['title'] ?? ''}',
                                style: TextStyle(
                                  fontWeight: unread
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                )),
                            subtitle: Text('${item['body'] ?? ''}'),
                            trailing: Text(
                              formatWhen(item['created_at']),
                              style: TextStyle(fontSize: 10.5, color: muted),
                            ),
                          ),
                        );
                      },
                    ),
              ),
      ),
    );
  }
}

/// Minimal Fluent pull-to-refresh wrapper for scrollable lists.
class _PullRefresh extends StatefulWidget {
  const _PullRefresh({required this.onRefresh, required this.child});

  final Future<void> Function() onRefresh;
  final Widget child;

  @override
  State<_PullRefresh> createState() => _PullRefreshState();
}

class _PullRefreshState extends State<_PullRefresh> {
  double _drag = 0;
  bool _refreshing = false;

  bool _onNotification(ScrollNotification notification) {
    if (_refreshing) return false;
    if (notification is OverscrollNotification &&
        notification.overscroll < 0) {
      _drag += -notification.overscroll;
    } else if (notification is ScrollEndNotification) {
      final trigger = _drag > 60;
      _drag = 0;
      if (trigger) _refresh();
    }
    return false;
  }

  Future<void> _refresh() async {
    if (_refreshing) return;
    setState(() => _refreshing = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        NotificationListener<ScrollNotification>(
          onNotification: _onNotification,
          child: widget.child,
        ),
        if (_refreshing)
          const Positioned(
            top: 10,
            left: 0,
            right: 0,
            child: Center(
              child: SizedBox(
                width: 22,
                height: 22,
                child: ProgressRing(strokeWidth: 2),
              ),
            ),
          ),
      ],
    );
  }
}
