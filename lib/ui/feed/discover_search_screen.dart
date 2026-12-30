import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../l10n/business_types.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../profile/account_profile_route.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/app_search_field.dart';
import '../feed/post_detail_screen.dart';
import '../chat/chat_room_screen.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Global search across messages, accounts, posts and Reels.
class DiscoverSearchScreen extends StatefulWidget {
  const DiscoverSearchScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  State<DiscoverSearchScreen> createState() => _DiscoverSearchScreenState();
}

class _DiscoverSearchScreenState extends State<DiscoverSearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _loading = false;
  String _query = '';
  String? _error;
  late int _tab;
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _accounts = [];
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _reels = [];
  Map<int, Map<String, dynamic>> _conversations = {};

  @override
  void initState() {
    super.initState();
    _tab = widget.initialTab.clamp(0, 3);
    _loadConversations();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  Future<void> _loadConversations() async {
    try {
      final data = await context.read<AuthStore>().api.get('conversations');
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>().map(
              (e) => Map<String, dynamic>.from(e),
            )
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _conversations = {
          for (final row in rows)
            if (row['conversation_id'] is int)
              row['conversation_id'] as int: row,
        };
      });
    } catch (_) {}
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    final query = value.trim();
    setState(() => _query = query);
    if (query.length < 2) {
      setState(() {
        _messages = [];
        _accounts = [];
        _posts = [];
        _reels = [];
        _loading = false;
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(query));
  }

  List<Map<String, dynamic>> _rows(Object? data) {
    if (data is Map && data['data'] is List) {
      return (data['data'] as List)
          .whereType<Map>()
          .map((e) => Map<String, dynamic>.from(e))
          .toList();
    }
    return [];
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final api = context.read<AuthStore>().api;
      final results = await Future.wait([
        api.get('messages/search', query: {'q': query}),
        api.get('accounts/search', query: {'q': query, 'limit': '20'}),
        api.get('posts/search', query: {'q': query, 'limit': '20'}),
        api.get(
          'posts/search',
          query: {'q': query, 'limit': '20', 'kind': 'reel'},
        ),
      ]);
      if (!mounted || query != _query) return;
      setState(() {
        _messages = _rows(results[0]);
        _accounts = _rows(results[1]);
        _posts = _rows(results[2]);
        _reels = _rows(results[3]);
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _loading = false;
        _error = apiErrorMessage(context, error);
      });
    }
  }

  String _conversationTitle(int id) {
    final item = _conversations[id];
    if (item == null) return UiText.t(context, 'Percakapan');
    if (item['type'] == 'group') {
      final title = '${item['title'] ?? ''}'.trim();
      return title.isEmpty ? UiText.t(context, 'Grup') : title;
    }
    final peer = item['peer'];
    if (peer is Map) {
      final name = '${peer['display_name'] ?? ''}'.trim();
      if (name.isNotEmpty) return name;
      final handle = '${peer['handle'] ?? ''}'.trim();
      if (handle.isNotEmpty) return '@$handle';
    }
    return UiText.t(context, 'Percakapan');
  }

  Widget _messageTab() {
    if (_messages.isEmpty) return _empty('Tidak ada pesan yang cocok.');
    return ListView.separated(
      itemCount: _messages.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (context, index) {
        final m = _messages[index];
        final conversationId = m['conversation_id'];
        final body = '${m['body'] ?? ''}';
        final display = body.startsWith('e2ee:v1:')
            ? UiText.t(context, 'Pesan terenkripsi')
            : body.startsWith('sticker:')
            ? body.substring(8)
            : body.startsWith('gif:')
            ? 'GIF'
            : body;
        return ListTile(
          margin: EdgeInsets.zero,
          shape: const RoundedRectangleBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 2,
          ),
          leading: const Icon(FluentIcons.chat, size: 20),
          title: Text(
            conversationId is int
                ? _conversationTitle(conversationId)
                : UiText.t(context, 'Percakapan'),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '${m['sender_name'] ?? ''}${'${m['sender_name'] ?? ''}'.isEmpty ? '' : ': '}$display',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 12),
          ),
          trailing: Text(
            timeAgo('${m['created_at'] ?? ''}'),
            style: TextStyle(
              fontSize: 10.5,
              color: FluentTheme.of(context).resources.textFillColorSecondary,
            ),
          ),
          onPressed:
              conversationId is int && _conversations[conversationId] != null
              ? () => Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => ChatRoomScreen(
                      conversation: _conversations[conversationId]!,
                    ),
                  ),
                )
              : null,
        );
      },
    );
  }

  Widget _accountsTab() {
    if (_accounts.isEmpty) return _empty('Tidak ada akun yang cocok.');
    return ListView.separated(
      itemCount: _accounts.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (context, index) {
        final account = _accounts[index];
        final accountId = (account['account_id'] as num?)?.toInt();
        final typeCode = '${account['type_code'] ?? 'personal'}';
        final handle = '@${account['handle'] ?? ''}';
        final subtitle = typeCode == 'personal'
            ? handle
            : '$handle · ${businessTypeName(context, typeCode, typeCode)}';
        return ListTile(
          margin: EdgeInsets.zero,
          shape: const RoundedRectangleBorder(),
          contentPadding: const EdgeInsets.symmetric(
            horizontal: 12,
            vertical: 2,
          ),
          leading: AccountTypeAvatar(
            account: account,
            radius: 18,
            persist: false,
          ),
          title: Text(
            '${account['display_name'] ?? ''}',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            subtitle,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(fontSize: 11.5),
          ),
          onPressed: accountId == null
              ? null
              : () => openAccountProfile(
                  context,
                  accountId,
                  initialName: '${account['display_name'] ?? ''}',
                ),
        );
      },
    );
  }

  Widget _postTab(List<Map<String, dynamic>> posts, {bool reels = false}) {
    if (posts.isEmpty) {
      return _empty(
        reels ? 'Tidak ada Reels yang cocok.' : 'Tidak ada post yang cocok.',
      );
    }
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    return ListView.separated(
      itemCount: posts.length,
      separatorBuilder: (_, __) => const Divider(),
      itemBuilder: (context, index) {
        final post = posts[index];
        final account = post['account'] is Map
            ? Map<String, dynamic>.from(post['account'] as Map)
            : <String, dynamic>{};
        final media = post['media'] is List ? post['media'] as List : const [];
        final first = media.isNotEmpty && media.first is Map
            ? Map<String, dynamic>.from(media.first as Map)
            : null;
        final isVideo =
            first != null && '${first['mime'] ?? ''}'.startsWith('video/');
        final id = (post['post_id'] as num?)?.toInt();
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: id == null
              ? null
              : () => Navigator.of(context).push(
                  FluentPageRoute<void>(
                    builder: (_) => PostDetailScreen(postId: id, initial: post),
                  ),
                ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: first == null
                        ? ColoredBox(
                            color: theme
                                .resources
                                .cardBackgroundFillColorSecondary,
                            child: const Icon(FluentIcons.articles, size: 22),
                          )
                        : isVideo
                        ? ColoredBox(
                            color: Colors.black.withValues(alpha: 0.87),
                            child: const Icon(
                              FluentIcons.play,
                              color: Colors.white,
                              size: 26,
                            ),
                          )
                        : AppNetworkImage(
                            url: AppConfig.absoluteUrl('${first['url'] ?? ''}'),
                            fit: BoxFit.cover,
                            lowQuality: true,
                            thumbnailWidth: 120,
                            showProgress: false,
                          ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        '${account['display_name'] ?? ''} · ${timeAgo('${post['created_at'] ?? ''}')}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(fontSize: 11.5, color: muted),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${post['caption'] ?? ''}'.trim().isEmpty
                            ? (reels
                                  ? UiText.t(context, 'Reels')
                                  : UiText.t(context, 'Post'))
                            : '${post['caption']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontSize: 13),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 6),
                Icon(
                  isVideo ? FluentIcons.video : FluentIcons.chevron_right,
                  size: 18,
                  color: muted,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _empty(String text) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ExcludeSemantics(
              child: Icon(FluentIcons.search, size: 32, color: muted),
            ),
            const SizedBox(height: 8),
            Text(
              UiText.t(context, text),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: muted),
            ),
          ],
        ),
      ),
    );
  }

  Widget _tabButton(int index, String label) {
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 4),
      child: ToggleButton(
        checked: _tab == index,
        onChanged: (_) => setState(() => _tab = index),
        child: Text(
          label,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final hasQuery = _query.length >= 2;
    return AppScaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: FluentLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(FluentIcons.back, size: 18),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: AppSearchField(
          controller: _controller,
          hint: UiText.t(context, 'Cari pesan, akun, post, Reels…'),
          onChanged: _onChanged,
          showClear: _query.isNotEmpty,
          onClear: () {
            _controller.clear();
            _onChanged('');
          },
        ),
      ),
      body: Column(
        children: [
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(12, 6, 12, 4),
            child: Row(
              children: [
                _tabButton(
                  0,
                  '${UiText.t(context, 'Pesan')}${hasQuery ? ' (${_messages.length})' : ''}',
                ),
                _tabButton(
                  1,
                  '${UiText.t(context, 'Akun')}${hasQuery ? ' (${_accounts.length})' : ''}',
                ),
                _tabButton(
                  2,
                  '${UiText.t(context, 'Post')}${hasQuery ? ' (${_posts.length})' : ''}',
                ),
                _tabButton(
                  3,
                  '${UiText.t(context, 'Reels')}${hasQuery ? ' (${_reels.length})' : ''}',
                ),
              ],
            ),
          ),
          const Divider(),
          Expanded(
            child: !hasQuery
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        UiText.t(
                          context,
                          'Ketik minimal 2 karakter untuk mencari pesan, akun, post, atau Reels.',
                        ),
                        textAlign: TextAlign.center,
                        style: TextStyle(color: muted),
                      ),
                    ),
                  )
                : _loading
                ? const Center(child: ProgressRing())
                : _error != null
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          ExcludeSemantics(
                            child: Icon(
                              FluentIcons.cloud,
                              size: 32,
                              color: muted,
                            ),
                          ),
                          const SizedBox(height: 8),
                          ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 300),
                            child: Text(
                              _error!,
                              textAlign: TextAlign.center,
                              style: TextStyle(fontSize: 13, color: muted),
                            ),
                          ),
                          const SizedBox(height: 10),
                          FilledButton(
                            onPressed: () => _search(_query),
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
                : switch (_tab) {
                    0 => _messageTab(),
                    1 => _accountsTab(),
                    2 => _postTab(_posts),
                    _ => _postTab(_reels, reels: true),
                  },
          ),
        ],
      ),
    );
  }
}
