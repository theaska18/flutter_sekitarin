import 'dart:async';

import 'package:flutter/material.dart';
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
  List<Map<String, dynamic>> _messages = [];
  List<Map<String, dynamic>> _accounts = [];
  List<Map<String, dynamic>> _posts = [];
  List<Map<String, dynamic>> _reels = [];
  Map<int, Map<String, dynamic>> _conversations = {};

  @override
  void initState() {
    super.initState();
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
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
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
        api.get('posts/search', query: {'q': query, 'limit': '20', 'kind': 'reel'}),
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
      separatorBuilder: (_, __) => const Divider(height: 1),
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
          dense: true,
          leading: const Icon(Icons.chat_bubble_outline, size: 20),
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
            style: const TextStyle(fontSize: 10.5),
          ),
          onTap: conversationId is int && _conversations[conversationId] != null
              ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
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
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final account = _accounts[index];
        final accountId = (account['account_id'] as num?)?.toInt();
        return ListTile(
          dense: true,
          leading: AccountTypeAvatar(
            account: account,
            radius: 18,
            persist: false,
          ),
          title: Text(
            '${account['display_name'] ?? ''}',
            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
          ),
          subtitle: Text(
            '@${account['handle'] ?? ''} · ${businessTypeName(context, '${account['type_code'] ?? 'personal'}', '${account['type_code'] ?? ''}')}',
            style: const TextStyle(fontSize: 11.5),
          ),
          onTap: accountId == null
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
    return ListView.separated(
      itemCount: posts.length,
      separatorBuilder: (_, __) => const Divider(height: 1),
      itemBuilder: (context, index) {
        final post = posts[index];
        final account = post['account'] is Map
            ? Map<String, dynamic>.from(post['account'] as Map)
            : <String, dynamic>{};
        final media = post['media'] is List ? post['media'] as List : const [];
        final first = media.isNotEmpty && media.first is Map
            ? Map<String, dynamic>.from(media.first as Map)
            : null;
        final isVideo = first != null && '${first['mime'] ?? ''}'.startsWith('video/');
        final id = (post['post_id'] as num?)?.toInt();
        return InkWell(
          onTap: id == null
              ? null
              : () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => PostDetailScreen(postId: id, initial: post),
                    ),
                  ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(8),
                  child: SizedBox(
                    width: 52,
                    height: 52,
                    child: first == null
                        ? ColoredBox(
                            color: Theme.of(context).colorScheme.surfaceContainerHigh,
                            child: const Icon(Icons.article_outlined, size: 22),
                          )
                        : isVideo
                            ? const ColoredBox(
                                color: Colors.black87,
                                child: Icon(
                                  Icons.play_circle_outline,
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
                        style: TextStyle(
                          fontSize: 11.5,
                          color: Theme.of(context).colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '${post['caption'] ?? ''}'.trim().isEmpty
                            ? (reels ? UiText.t(context, 'Reels') : UiText.t(context, 'Post'))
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
                  isVideo ? Icons.movie_creation_outlined : Icons.chevron_right,
                  size: 18,
                  color: Theme.of(context).colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _empty(String text) {
    return Center(
      child: Text(
        UiText.t(context, text),
        style: TextStyle(color: Theme.of(context).colorScheme.onSurfaceVariant),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DefaultTabController(
      length: 4,
      initialIndex: widget.initialTab,
      child: Scaffold(
        appBar: AppBar(
          titleSpacing: 0,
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
          bottom: TabBar(
            isScrollable: true,
            tabAlignment: TabAlignment.start,
            labelStyle: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700),
            tabs: [
              Tab(text: '${UiText.t(context, 'Pesan')}${_query.length >= 2 ? ' (${_messages.length})' : ''}'),
              Tab(text: '${UiText.t(context, 'Akun')}${_query.length >= 2 ? ' (${_accounts.length})' : ''}'),
              Tab(text: '${UiText.t(context, 'Post')}${_query.length >= 2 ? ' (${_posts.length})' : ''}'),
              Tab(text: '${UiText.t(context, 'Reels')}${_query.length >= 2 ? ' (${_reels.length})' : ''}'),
            ],
          ),
        ),
        body: _query.length < 2
            ? Center(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Text(
                    UiText.t(
                      context,
                      'Ketik minimal 2 karakter untuk mencari pesan, akun, post, atau Reels.',
                    ),
                    textAlign: TextAlign.center,
                    style: TextStyle(color: scheme.onSurfaceVariant),
                  ),
                ),
              )
            : _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(_error!, textAlign: TextAlign.center),
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: () => _search(_query),
                              child: Text(UiText.t(context, 'Coba lagi')),
                            ),
                          ],
                        ),
                      )
                    : TabBarView(
                        children: [
                          _messageTab(),
                          _accountsTab(),
                          _postTab(_posts),
                          _postTab(_reels, reels: true),
                        ],
                      ),
      ),
    );
  }
}
