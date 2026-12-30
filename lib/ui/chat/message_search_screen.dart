import 'dart:async';

import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_search_field.dart';
import '../widgets/account_type_avatar.dart';
import 'chat_room_screen.dart';

/// Global message search across all conversations of the signed-in user.
class MessageSearchScreen extends StatefulWidget {
  const MessageSearchScreen({super.key});

  @override
  State<MessageSearchScreen> createState() => _MessageSearchScreenState();
}

class _MessageSearchScreenState extends State<MessageSearchScreen> {
  final _controller = TextEditingController();
  Timer? _debounce;
  bool _loading = false;
  String _query = '';
  List<Map<String, dynamic>> _results = [];
  Map<int, Map<String, dynamic>> _conversations = {};
  String? _error;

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
        _results = [];
        _error = null;
        _loading = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 320), () => _search(query));
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final data = await context.read<AuthStore>().api.get(
            'messages/search',
            query: {'q': query},
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted || query != _query) return;
      setState(() {
        _results = rows;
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

  void _open(int conversationId) {
    final item = _conversations[conversationId];
    if (item == null) return;
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ChatRoomScreen(conversation: item),
      ),
    );
  }

  Widget _highlight(BuildContext context, String text) {
    final scheme = Theme.of(context).colorScheme;
    final query = _query.toLowerCase();
    if (query.isEmpty) {
      return Text(text, maxLines: 2, overflow: TextOverflow.ellipsis);
    }
    final lower = text.toLowerCase();
    final spans = <TextSpan>[];
    var start = 0;
    while (true) {
      final index = lower.indexOf(query, start);
      if (index < 0) {
        if (start < text.length) spans.add(TextSpan(text: text.substring(start)));
        break;
      }
      if (index > start) spans.add(TextSpan(text: text.substring(start, index)));
      spans.add(TextSpan(
        text: text.substring(index, index + query.length),
        style: TextStyle(
          fontWeight: FontWeight.w800,
          color: scheme.primary,
        ),
      ));
      start = index + query.length;
    }
    return Text.rich(
      TextSpan(children: spans),
      maxLines: 2,
      overflow: TextOverflow.ellipsis,
    );
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: AppSearchField(
          controller: _controller,
          hint: UiText.t(context, 'Cari pesan di semua chat…'),
          onChanged: _onChanged,
          showClear: _query.isNotEmpty,
          onClear: () {
            _controller.clear();
            _onChanged('');
          },
        ),
        titleSpacing: 0,
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        TextButton(
                          onPressed: () {
                            if (_query.length >= 2) _search(_query);
                          },
                          child: Text(UiText.t(context, 'Coba lagi')),
                        ),
                      ],
                    ),
                  ),
                )
              : _query.length < 2
                  ? Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Text(
                          UiText.t(
                            context,
                            'Ketik minimal 2 karakter untuk mencari pesan.',
                          ),
                          textAlign: TextAlign.center,
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      ),
                    )
                  : _results.isEmpty
                      ? Center(
                          child: Text(
                            UiText.t(context, 'Tidak ada pesan yang cocok.'),
                            style: TextStyle(color: scheme.onSurfaceVariant),
                          ),
                        )
                      : ListView.separated(
                          itemCount: _results.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final message = _results[index];
                            final conversationId = message['conversation_id'];
                            if (conversationId is! int) {
                              return const SizedBox.shrink();
                            }
                            final conversation = _conversations[conversationId];
                            final peer = conversation?['peer'];
                            final body = '${message['body'] ?? ''}';
                            final display = body.startsWith('sticker:')
                                ? body.substring(8)
                                : body;
                            return ListTile(
                              dense: true,
                              contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ),
                              leading: conversation == null
                                  ? CircleAvatar(
                                      radius: 18,
                                      backgroundColor: scheme.surfaceContainerHigh,
                                      child: const Icon(
                                        Icons.chat_bubble_outline,
                                        size: 17,
                                      ),
                                    )
                                  : AccountTypeAvatar(
                                      account: peer is Map
                                          ? Map<String, dynamic>.from(peer)
                                          : conversation,
                                      radius: 18,
                                      persist: false,
                                    ),
                              title: Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _conversationTitle(conversationId),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ),
                                  Text(
                                    timeAgo('${message['created_at'] ?? ''}'),
                                    style: TextStyle(
                                      fontSize: 10.5,
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  if ('${message['sender_name'] ?? ''}'
                                      .trim()
                                      .isNotEmpty)
                                    Text(
                                      '${message['sender_name']}',
                                      style: TextStyle(
                                        fontSize: 10.5,
                                        color: scheme.primary,
                                      ),
                                    ),
                                  _highlight(context, display),
                                ],
                              ),
                              onTap: conversation == null
                                  ? null
                                  : () => _open(conversationId),
                            );
                          },
                        ),
    );
  }
}
