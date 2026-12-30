import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';

/// List of broadcast channels (business announcements).
class ChannelsScreen extends StatefulWidget {
  const ChannelsScreen({super.key});

  @override
  State<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends State<ChannelsScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _channels = [];
  bool _loading = true;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'channels',
            query: _query.trim().isEmpty ? null : {'q': _query.trim()},
          );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _channels = rows;
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _toggleFollow(Map<String, dynamic> channel) async {
    try {
      final data = await context.read<AuthStore>().api.post(
            'channels/${channel['channel_id']}/follow',
            const {},
          );
      setState(() {
        channel['is_following'] = data['following'] == true;
        channel['followers_count'] = data['followers_count'] ?? channel['followers_count'];
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _create() async {
    final auth = context.read<AuthStore>();
    final businessAccounts = auth.accounts
        .where((a) => '${a['type_code'] ?? ''}' != 'personal')
        .toList();
    if (businessAccounts.isEmpty) {
      showErrorSnack(context, UiText.t(context, 'Belum ada akun bisnis'));
      return;
    }
    var accountId = businessAccounts.first['account_id'] as int;
    final name = TextEditingController();
    final desc = TextEditingController();
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Buat saluran')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                DropdownButtonFormField<int>(
                  initialValue: accountId,
                  isExpanded: true,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Akun bisnis'),
                    isDense: true,
                  ),
                  items: [
                    for (final account in businessAccounts)
                      DropdownMenuItem<int>(
                        value: account['account_id'] as int,
                        child: Text(
                          '${account['display_name'] ?? ''}',
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                  ],
                  onChanged: (value) {
                    if (value != null) setDialogState(() => accountId = value);
                  },
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: name,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Nama saluran'),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                TextField(
                  controller: desc,
                  maxLines: 2,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Deskripsi (opsional)'),
                    isDense: true,
                  ),
                ),
              ],
            ),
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
      ),
    );
    final body = {
      'account_id': accountId,
      'name': name.text.trim(),
      'description': desc.text.trim(),
    };
    name.dispose();
    desc.dispose();
    if (saved != true || !mounted || '${body['name']}'.isEmpty) return;
    try {
      await auth.api.post('channels', body);
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Saluran')),
        actions: [
          IconButton(
            tooltip: UiText.t(context, 'Buat saluran'),
            onPressed: _create,
            icon: const Icon(Icons.add),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
            child: TextField(
              controller: _search,
              onSubmitted: (_) {
                setState(() => _query = _search.text.trim());
                _load();
              },
              decoration: InputDecoration(
                isDense: true,
                prefixIcon: const Icon(Icons.search, size: 18),
                hintText: UiText.t(context, 'Cari saluran'),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _channels.isEmpty
                    ? Center(
                        child: Text(
                          UiText.t(context, 'Belum ada saluran.'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          itemCount: _channels.length,
                          separatorBuilder: (_, __) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final channel = _channels[index];
                            final account = channel['account'] is Map
                                ? Map<String, dynamic>.from(
                                    channel['account'] as Map)
                                : <String, dynamic>{};
                            final latest = channel['latest_post'] is Map
                                ? Map<String, dynamic>.from(
                                    channel['latest_post'] as Map)
                                : null;
                            return ListTile(
                              leading: AccountTypeAvatar(
                                account: account,
                                radius: 20,
                                persist: false,
                              ),
                              title: Text(
                                '${channel['name'] ?? ''}',
                                style: const TextStyle(
                                  fontSize: 13.5,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${account['display_name'] ?? ''} · ${channel['followers_count'] ?? 0} ${UiText.t(context, 'pengikut')}',
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  if (latest != null &&
                                      '${latest['body'] ?? ''}'
                                          .trim()
                                          .isNotEmpty)
                                    Text(
                                      '${latest['body']}',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 11.5,
                                        color: scheme.onSurfaceVariant,
                                      ),
                                    ),
                                ],
                              ),
                              trailing: channel['is_admin'] == true
                                  ? const Icon(Icons.edit_outlined, size: 18)
                                  : TextButton(
                                      onPressed: () => _toggleFollow(channel),
                                      child: Text(
                                        UiText.t(
                                          context,
                                          channel['is_following'] == true
                                              ? 'Mengikuti'
                                              : 'Ikuti',
                                        ),
                                        style: const TextStyle(fontSize: 12),
                                      ),
                                    ),
                              onTap: () async {
                                await Navigator.of(context).push(
                                  MaterialPageRoute<void>(
                                    builder: (_) => ChannelScreen(
                                      channel: channel,
                                    ),
                                  ),
                                );
                                _load();
                              },
                            );
                          },
                        ),
                      ),
          ),
        ],
      ),
    );
  }
}

/// Channel detail with posts, follow toggle and composer for admins.
class ChannelScreen extends StatefulWidget {
  const ChannelScreen({super.key, required this.channel});

  final Map<String, dynamic> channel;

  @override
  State<ChannelScreen> createState() => _ChannelScreenState();
}

class _ChannelScreenState extends State<ChannelScreen> {
  final _post = TextEditingController();
  List<Map<String, dynamic>> _posts = [];
  bool _loading = true;
  bool _busy = false;
  late Map<String, dynamic> _channel =
      Map<String, dynamic>.from(widget.channel);

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _post.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    try {
      final api = context.read<AuthStore>().api;
      final results = await Future.wait([
        api.get('channels/${_channel['channel_id']}/posts'),
        api.get('channels/${_channel['channel_id']}'),
      ]);
      final rows = results[0] is Map && results[0]['data'] is List
          ? (results[0]['data'] as List)
              .whereType<Map>()
              .map((e) => Map<String, dynamic>.from(e))
              .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _posts = rows;
        if (results[1] is Map && results[1]['channel'] is Map) {
          _channel = Map<String, dynamic>.from(results[1]['channel'] as Map);
        }
        _loading = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loading = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _toggleFollow() async {
    try {
      final data = await context.read<AuthStore>().api.post(
            'channels/${_channel['channel_id']}/follow',
            const {},
          );
      setState(() {
        _channel['is_following'] = data['following'] == true;
        _channel['followers_count'] =
            data['followers_count'] ?? _channel['followers_count'];
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _send() async {
    final text = _post.text.trim();
    if (text.isEmpty || _busy) return;
    setState(() => _busy = true);
    try {
      await context.read<AuthStore>().api.post(
            'channels/${_channel['channel_id']}/posts',
            {'body': text},
          );
      _post.clear();
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _delete(Map<String, dynamic> post) async {
    try {
      await context.read<AuthStore>().api.delete(
            'channels/${_channel['channel_id']}/posts/${post['post_id']}',
          );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final account = _channel['account'] is Map
        ? Map<String, dynamic>.from(_channel['account'] as Map)
        : <String, dynamic>{};
    final isAdmin = _channel['is_admin'] == true;
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              '${_channel['name'] ?? ''}',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 16),
            ),
            Text(
              '${account['display_name'] ?? ''} · ${_channel['followers_count'] ?? 0} ${UiText.t(context, 'pengikut')}',
              style: const TextStyle(fontSize: 11),
            ),
          ],
        ),
        actions: [
          if (!isAdmin)
            TextButton(
              onPressed: _toggleFollow,
              child: Text(
                UiText.t(
                  context,
                  _channel['is_following'] == true ? 'Mengikuti' : 'Ikuti',
                ),
              ),
            ),
        ],
      ),
      body: Column(
        children: [
          if ('${_channel['description'] ?? ''}'.trim().isNotEmpty)
            Container(
              width: double.infinity,
              padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
              color: scheme.surfaceContainerLow,
              child: Text(
                '${_channel['description']}',
                style: const TextStyle(fontSize: 12),
              ),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _posts.isEmpty
                    ? Center(
                        child: Text(
                          UiText.t(context, 'Belum ada pengumuman.'),
                          style: TextStyle(color: scheme.onSurfaceVariant),
                        ),
                      )
                    : RefreshIndicator(
                        onRefresh: _load,
                        child: ListView.separated(
                          padding: const EdgeInsets.all(10),
                          itemCount: _posts.length,
                          separatorBuilder: (_, __) =>
                              const SizedBox(height: 8),
                          itemBuilder: (context, index) {
                            final post = _posts[index];
                            final mediaId = post['media_id'];
                            return Card(
                              margin: EdgeInsets.zero,
                              child: Padding(
                                padding: const EdgeInsets.all(12),
                                child: Column(
                                  crossAxisAlignment:
                                      CrossAxisAlignment.start,
                                  children: [
                                    Row(
                                      children: [
                                        Expanded(
                                          child: Text(
                                            '${post['sender_name'] ?? ''} · ${timeAgo('${post['created_at'] ?? ''}')}',
                                            style: TextStyle(
                                              fontSize: 11,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                        if (isAdmin)
                                          InkWell(
                                            onTap: () => _delete(post),
                                            child: Icon(
                                              Icons.delete_outline,
                                              size: 17,
                                              color: scheme.error,
                                            ),
                                          ),
                                      ],
                                    ),
                                    if ('${post['body'] ?? ''}'
                                        .trim()
                                        .isNotEmpty)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 4),
                                        child: Text(
                                          '${post['body']}',
                                          style: const TextStyle(
                                            fontSize: 13.5,
                                            height: 1.35,
                                          ),
                                        ),
                                      ),
                                    if (mediaId is num)
                                      Padding(
                                        padding: const EdgeInsets.only(top: 8),
                                        child: ClipRRect(
                                          borderRadius:
                                              BorderRadius.circular(10),
                                          child: AppNetworkImage(
                                            url: AppConfig.absoluteUrl(
                                              '/api/v1/media/${mediaId.toInt()}',
                                            ),
                                            height: 180,
                                            width: double.infinity,
                                            fit: BoxFit.cover,
                                          ),
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
          ),
          if (isAdmin)
            SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(10, 6, 10, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _post,
                        minLines: 1,
                        maxLines: 3,
                        decoration: InputDecoration(
                          isDense: true,
                          hintText: UiText.t(context, 'Tulis pengumuman…'),
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton.filled(
                      onPressed: _busy ? null : _send,
                      icon: const Icon(Icons.send, size: 19),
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
