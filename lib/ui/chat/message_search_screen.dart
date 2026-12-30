import 'dart:async';

import 'package:provider/provider.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/app_search_field.dart';
import '../widgets/account_type_avatar.dart';
import 'chat_room_screen.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import '../widgets/fluent/app_scaffold.dart';
import '../theme.dart';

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
      FluentPageRoute<void>(
        builder: (_) => ChatRoomScreen(conversation: item),
      ),
    );
  }

  Widget _highlight(BuildContext context, String text) {
    final scheme = _schemeOf(context);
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
    final scheme = _schemeOf(context);
    return AppScaffold(appBar: AppBar(leading: Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: AppSearchField(
          controller: _controller,
          hint: UiText.t(context, 'Cari pesan di semua chat…'),
          onChanged: _onChanged,
          showClear: _query.isNotEmpty,
          onClear: () {
            _controller.clear();
            _onChanged('');
          },
        )), body: _loading
          ? const Center(child: ProgressRing())
          : _error != null
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Text(_error!, textAlign: TextAlign.center),
                        const SizedBox(height: 8),
                        Button(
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
                          separatorBuilder: (_, __) => const Divider(size: 1),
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
                            return ListTile(contentPadding: const EdgeInsets.symmetric(
                                horizontal: 12,
                                vertical: 2,
                              ), leading: conversation == null
                                  ? _CircleAvatar(radius: 18, backgroundColor: scheme.surfaceContainerHigh, child: const Icon(
                                        Icons.chat_bubble_outline,
                                        size: 17,
                                      ))
                                  : AccountTypeAvatar(
                                      account: peer is Map
                                          ? Map<String, dynamic>.from(peer)
                                          : conversation,
                                      radius: 18,
                                      persist: false,
                                    ), title: Row(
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
                              ), subtitle: Column(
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
                              ), onPressed: conversation == null
                                  ? null
                                  : () => _open(conversationId));
                          },
                        ));
  }
}

class _Cs {
  _Cs(BuildContext context) : _t = FluentTheme.of(context) {
    _p = context.sekitar;
  }
  final FluentThemeData _t;
  late final SekitarColors _p;
  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondary => _t.accentColor.normal;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.12);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => _p.accent;
  Color get tertiaryContainer => _p.accent.withValues(alpha: 0.14);
  Color get onTertiaryContainer => _t.resources.textFillColorPrimary;
  Color get surface => _t.micaBackgroundColor;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow => _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => _p.danger;
  Color get onError => Colors.white;
  Color get errorContainer => _p.dangerContainer;
  Color get onErrorContainer => _p.onDangerContainer;
  Color get shadow => _t.shadowColor;
  Color get inverseSurface => _t.brightness == Brightness.dark ? const Color(0xFFE8E8E8) : const Color(0xFF2B2B2B);
  Color get onInverseSurface => _t.brightness == Brightness.dark ? const Color(0xFF1A1A1A) : const Color(0xFFFFFFFF);
}

_Cs _schemeOf(BuildContext context) => _Cs(context);


class _CircleAvatar extends StatelessWidget {
  const _CircleAvatar({this.radius = 20, this.backgroundColor, this.child});
  final double radius;
  final Color? backgroundColor;
  final Widget? child;
  @override
  Widget build(BuildContext context) {
    final size = radius * 2;
    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: backgroundColor ?? context.sekitar.muted.withValues(alpha: 0.15),
      ),
      child: child,
    );
  }
}
