// ignore_for_file: unused_element_parameter
import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/inline_message.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import 'package:flutter/services.dart';

/// List of broadcast channels (business announcements).
class ChannelsScreen extends StatefulWidget {
  const ChannelsScreen({super.key});

  @override
  State<ChannelsScreen> createState() => _ChannelsScreenState();
}

class _ChannelsScreenState extends State<ChannelsScreen> {
  final _search = TextEditingController();
  List<Map<String, dynamic>> _channels = [];
  final Set<int> _followingBusy = {};
  bool _loading = true;
  bool _searching = false;
  String? _error;
  String _query = '';
  Timer? _debounce;
  int _requestId = 0;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _search.dispose();
    super.dispose();
  }

  Future<void> _load({bool fromPull = false}) async {
    final request = ++_requestId;
    final query = _query.trim();
    if (!fromPull && mounted) {
      setState(() {
        _searching = true;
        _error = null;
      });
    }
    try {
      final data = await context.read<AuthStore>().api.get(
        'channels',
        query: query.isEmpty ? null : {'q': query},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      if (!mounted || request != _requestId) return;
      setState(() {
        _channels = rows;
        _loading = false;
        _searching = false;
        _error = null;
      });
    } catch (error) {
      if (!mounted || request != _requestId) return;
      setState(() {
        _loading = false;
        _searching = false;
        _error = apiErrorMessage(context, error);
      });
    }
  }

  void _onSearchChanged(String _) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 320), () {
      if (!mounted) return;
      final query = _search.text.trim();
      if (query == _query) return;
      setState(() => _query = query);
      _load();
    });
  }

  void _submitSearch() {
    _debounce?.cancel();
    final query = _search.text.trim();
    if (query == _query) {
      _load(fromPull: true);
      return;
    }
    setState(() => _query = query);
    _load();
  }

  void _clearSearch() {
    _debounce?.cancel();
    _search.clear();
    if (_query.isEmpty) {
      setState(() {});
      return;
    }
    setState(() => _query = '');
    _load();
  }

  Future<void> _toggleFollow(Map<String, dynamic> channel) async {
    final id = channel['channel_id'];
    if (id is! int || _followingBusy.contains(id)) return;
    setState(() => _followingBusy.add(id));
    try {
      final data = await context.read<AuthStore>().api.post(
        'channels/$id/follow',
        const {},
      );
      if (!mounted) return;
      setState(() {
        channel['is_following'] = data['following'] == true;
        channel['followers_count'] =
            data['followers_count'] ?? channel['followers_count'];
      });
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _followingBusy.remove(id));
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
    final saved = await showAppDialog(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Buat saluran')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      UiText.t(dialogContext, 'Akun bisnis'),
                      style: const TextStyle(
                        fontSize: 12.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: 4),
                    ComboBox<int>(
                      value: accountId,
                      isExpanded: true,
                      items: [
                        for (final account in businessAccounts)
                          ComboBoxItem<int>(
                            value: account['account_id'] as int,
                            child: Text(
                              '${account['display_name'] ?? ''}',
                              overflow: TextOverflow.ellipsis,
                            ),
                          ),
                      ],
                      onChanged: (value) {
                        if (value != null) {
                          setDialogState(() => accountId = value);
                        }
                      },
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _TField(
                  controller: name,
                  label: UiText.t(dialogContext, 'Nama saluran'),
                ),
                const SizedBox(height: 8),
                _TField(
                  controller: desc,
                  maxLines: 2,
                  label: UiText.t(dialogContext, 'Deskripsi (opsional)'),
                ),
              ],
            ),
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
      if (!mounted) return;
      _debounce?.cancel();
      _search.clear();
      setState(() => _query = '');
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Widget _channelCard(
    BuildContext context,
    Map<String, dynamic> channel,
    Color cardColor,
    Color borderColor,
    Color accent,
    Color muted,
  ) {
    final account = channel['account'] is Map
        ? Map<String, dynamic>.from(channel['account'] as Map)
        : <String, dynamic>{};
    final latest = channel['latest_post'] is Map
        ? Map<String, dynamic>.from(channel['latest_post'] as Map)
        : null;
    final isAdmin = channel['is_admin'] == true;
    final following = channel['is_following'] == true;
    final id = channel['channel_id'];
    final busy = id is int && _followingBusy.contains(id);
    final followers = channel['followers_count'] ?? 0;
    final latestBody = latest == null ? '' : '${latest['body'] ?? ''}'.trim();

    Future<void> open() async {
      await Navigator.of(context).push(
        FluentPageRoute<void>(
          builder: (_) => ChannelScreen(channel: channel),
        ),
      );
      if (mounted) _load(fromPull: true);
    }

    return Container(
      decoration: BoxDecoration(
        color: cardColor,
        borderRadius: BorderRadius.circular(8),
        border: Border.all(color: borderColor),
      ),
      clipBehavior: Clip.antiAlias,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: open,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(10, 8, 8, 8),
          child: Row(
            children: [
              AccountTypeAvatar(
                account: account,
                radius: 18,
                persist: false,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      '${channel['name'] ?? ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      '${account['display_name'] ?? ''} · $followers ${UiText.t(context, 'pengikut')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 10.5, color: muted),
                    ),
                    if (latestBody.isNotEmpty)
                      Text(
                        latestBody,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontSize: 11,
                          color: muted,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              if (isAdmin)
                Container(
                  width: 28,
                  height: 28,
                  decoration: BoxDecoration(
                    color: accent.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(6),
                  ),
                  child: Icon(
                    FluentIcons.edit,
                    size: 15,
                    color: accent,
                  ),
                )
              else
                SizedBox(
                  height: 32,
                  child: following
                      ? OutlinedButton(
                          onPressed: busy ? null : () => _toggleFollow(channel),
                          style: ButtonStyle(
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 8),
                            ),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(6),
                              ),
                            ),
                          ),
                          child: busy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: ProgressRing(strokeWidth: 2),
                                )
                              : Text(
                                  UiText.t(context, 'Mengikuti'),
                                  style: const TextStyle(fontSize: 11),
                                ),
                        )
                      : FilledButton(
                          onPressed: busy ? null : () => _toggleFollow(channel),
                          style: ButtonStyle(
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 10),
                            ),
                          ),
                          child: busy
                              ? const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: ProgressRing(strokeWidth: 2),
                                )
                              : Text(
                                  UiText.t(context, 'Ikuti'),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                        ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _emptyState(
    BuildContext context,
    Color accent,
    Color muted,
    bool hasQuery,
  ) {
    return Center(
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(
          24,
          12,
          24,
          24 + MediaQuery.viewPaddingOf(context).bottom,
        ),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 320),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 52,
                height: 52,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: 0.12),
                  shape: BoxShape.circle,
                ),
                child: Icon(
                  hasQuery ? FluentIcons.search : FluentIcons.megaphone,
                  size: 24,
                  color: accent,
                ),
              ),
              const SizedBox(height: 10),
              Text(
                hasQuery
                    ? UiText.t(context, 'Tidak ada saluran yang cocok')
                    : UiText.t(context, 'Belum ada saluran.'),
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (!hasQuery) ...[
                const SizedBox(height: 4),
                Text(
                  UiText.t(
                    context,
                    'Buat saluran untuk mengirim pengumuman ke pengikut.',
                  ),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 11.5,
                    height: 1.35,
                    color: muted,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              SizedBox(
                height: 36,
                child: hasQuery
                    ? OutlinedButton(
                        onPressed: _clearSearch,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.clear, size: 15),
                            const SizedBox(width: 5),
                            Text(
                              UiText.t(context, 'Hapus filter'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      )
                    : FilledButton(
                        onPressed: _create,
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.add, size: 15),
                            const SizedBox(width: 5),
                            Text(
                              UiText.t(context, 'Buat saluran'),
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.normal;
    final muted = theme.resources.textFillColorSecondary;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;
    final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
    final hasQuery = _query.trim().isNotEmpty;

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Saluran'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 4),
            child: Tooltip(
              message: UiText.t(context, 'Muat ulang'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _searching ? null : () => _load(fromPull: true),
                icon: _searching
                    ? const SizedBox(
                        width: 15,
                        height: 15,
                        child: ProgressRing(strokeWidth: 2),
                      )
                    : const Icon(FluentIcons.refresh, size: 18),
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsetsDirectional.only(end: 6),
            child: Tooltip(
              message: UiText.t(context, 'Buat saluran'),
              child: IconButton(
                iconButtonMode: IconButtonMode.small,
                onPressed: _create,
                icon: const Icon(FluentIcons.add, size: 18),
              ),
            ),
          ),
        ],
      ),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 760),
                child: _TField(
                  controller: _search,
                  onChanged: _onSearchChanged,
                  onSubmitted: (_) => _submitSearch(),
                  placeholder: UiText.t(context, 'Cari saluran'),
                  prefixIcon: const Icon(FluentIcons.search, size: 18),
                  suffixIcon: ValueListenableBuilder<TextEditingValue>(
                    valueListenable: _search,
                    builder: (context, value, _) {
                      if (value.text.isEmpty) return const SizedBox.shrink();
                      return Tooltip(
                        message: UiText.t(context, 'Hapus'),
                        child: IconButton(
                          iconButtonMode: IconButtonMode.small,
                          onPressed: _clearSearch,
                          icon: Icon(
                            FluentIcons.clear,
                            size: 15,
                            color: muted,
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ),
            ),
          ),
          Expanded(
            child: _loading
                ? const Center(child: ProgressRing())
                : _error != null && _channels.isEmpty
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 420),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                InlineMessage(_error!, isError: true),
                                const SizedBox(height: 10),
                                SizedBox(
                                  height: 38,
                                  child: OutlinedButton(
                                    onPressed: () => _load(),
                                    child: Text(
                                      UiText.t(context, 'Coba lagi'),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      )
                    : _channels.isEmpty
                        ? _emptyState(context, accent, muted, hasQuery)
                        : _Refreshable(
                            onRefresh: () => _load(fromPull: true),
                            child: LayoutBuilder(
                              builder: (context, constraints) {
                                final columns = constraints.maxWidth >= 640
                                    ? 2
                                    : 1;
                                final sidePadding = constraints.maxWidth > 920
                                    ? (constraints.maxWidth - 920) / 2
                                    : 12.0;
                                return GridView.builder(
                                  padding: EdgeInsets.fromLTRB(
                                    sidePadding,
                                    4,
                                    sidePadding,
                                    16 + bottomInset,
                                  ),
                                  gridDelegate:
                                      SliverGridDelegateWithFixedCrossAxisCount(
                                        crossAxisCount: columns,
                                        mainAxisExtent: 76,
                                        mainAxisSpacing: 8,
                                        crossAxisSpacing: 8,
                                      ),
                                  itemCount: _channels.length,
                                  itemBuilder: (context, index) => _channelCard(
                                    context,
                                    _channels[index],
                                    cardColor,
                                    borderColor,
                                    accent,
                                    muted,
                                  ),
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
  late Map<String, dynamic> _channel = Map<String, dynamic>.from(
    widget.channel,
  );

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
    final scheme = _schemeOf(context);
    final account = _channel['account'] is Map
        ? Map<String, dynamic>.from(_channel['account'] as Map)
        : <String, dynamic>{};
    final isAdmin = _channel['is_admin'] == true;
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              '${_channel['name'] ?? ''}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 15.5, fontWeight: FontWeight.w600),
            ),
            Text(
              '${account['display_name'] ?? ''} · ${_channel['followers_count'] ?? 0} ${UiText.t(context, 'pengikut')}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 10.5),
            ),
          ],
        ),
        actions: [
          if (!isAdmin)
            Button(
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
                ? const Center(child: ProgressRing())
                : _posts.isEmpty
                ? Center(
                    child: Text(
                      UiText.t(context, 'Belum ada pengumuman.'),
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  )
                : _Refreshable(
                    onRefresh: _load,
                    child: ListView.separated(
                      padding: const EdgeInsets.all(10),
                      itemCount: _posts.length,
                      separatorBuilder: (_, __) => const SizedBox(height: 8),
                      itemBuilder: (context, index) {
                        final post = _posts[index];
                        final mediaId = post['media_id'];
                        return Card(
                          margin: EdgeInsets.zero,
                          child: Padding(
                            padding: const EdgeInsets.all(12),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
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
                                      GestureDetector(
                                        onTap: () => _delete(post),
                                        child: Icon(
                                          FluentIcons.delete,
                                          size: 17,
                                          color: scheme.error,
                                        ),
                                      ),
                                  ],
                                ),
                                if ('${post['body'] ?? ''}'.trim().isNotEmpty)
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
                                      borderRadius: BorderRadius.circular(8),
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
                      child: _TField(
                        controller: _post,
                        maxLines: 3,
                        minLines: 1,
                        placeholder: UiText.t(context, 'Tulis pengumuman…'),
                      ),
                    ),
                    const SizedBox(width: 6),
                    IconButton(
                      onPressed: _busy ? null : _send,
                      icon: const Icon(FluentIcons.send, size: 19),
                      style: ButtonStyle(
                        backgroundColor: WidgetStatePropertyAll(
                          FluentTheme.of(
                            context,
                          ).accentColor.normal.withValues(alpha: 0.14),
                        ),
                      ),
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

class _LocalScheme {
  _LocalScheme(this.context);
  final BuildContext context;
  FluentThemeData get _t => FluentTheme.of(context);

  Color get primary => _t.accentColor.normal;
  Color get onPrimary => _t.accentColor.basedOnLuminance();
  Color get primaryContainer => _t.accentColor.normal.withValues(alpha: 0.16);
  Color get onPrimaryContainer => _t.resources.textFillColorPrimary;
  Color get secondaryContainer => _t.accentColor.normal.withValues(alpha: 0.10);
  Color get onSecondaryContainer => _t.resources.textFillColorPrimary;
  Color get tertiary => context.sekitar.accent;
  Color get onSurface => _t.resources.textFillColorPrimary;
  Color get onSurfaceVariant => _t.resources.textFillColorSecondary;
  Color get surface => _t.micaBackgroundColor;
  Color get surfaceContainer => _t.cardColor;
  Color get surfaceContainerLow =>
      _t.resources.cardBackgroundFillColorSecondary;
  Color get surfaceContainerHigh => _t.resources.cardBackgroundFillColorDefault;
  Color get surfaceContainerHighest => _t.resources.controlFillColorSecondary;
  Color get outline => _t.resources.controlStrokeColorDefault;
  Color get outlineVariant => _t.resources.dividerStrokeColorDefault;
  Color get error => context.sekitar.danger;
  Color get errorContainer => context.sekitar.dangerContainer;
  Color get onErrorContainer => context.sekitar.onDangerContainer;
  Color get shadow => _t.shadowColor;
}

_LocalScheme _schemeOf(BuildContext context) => _LocalScheme(context);

class _Refreshable extends StatefulWidget {
  const _Refreshable({required this.onRefresh, required this.child});
  final Future<void> Function() onRefresh;
  final Widget child;
  @override
  State<_Refreshable> createState() => _RefreshableState();
}

class _RefreshableState extends State<_Refreshable> {
  bool _busy = false;
  Future<void> _run() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await widget.onRefresh();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return NotificationListener<ScrollNotification>(
      onNotification: (n) {
        if (n.metrics.pixels < -40 && !_busy) _run();
        return false;
      },
      child: Stack(
        children: [
          widget.child,
          if (_busy)
            const Positioned(
              top: 6,
              left: 0,
              right: 0,
              child: Center(child: ProgressRing(strokeWidth: 2)),
            ),
        ],
      ),
    );
  }
}

class _TField extends StatelessWidget {
  const _TField({
    super.key,
    this.controller,
    this.focusNode,
    this.label,
    this.placeholder,
    this.prefixText,
    this.prefixIcon,
    this.suffixIcon,
    this.helperText,
    this.errorText,
    this.maxLines = 1,
    this.minLines,
    this.maxLength,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.inputFormatters,
    this.onChanged,
    this.onSubmitted,
    this.onTap,
    this.obscureText = false,
    this.readOnly = false,
    this.autofocus = false,
    this.enabled = true,
    this.autocorrect = true,
    this.style,
    this.textAlign = TextAlign.start,
    this.scrollPadding,
  });

  final TextEditingController? controller;
  final FocusNode? focusNode;
  final String? label;
  final String? placeholder;
  final String? prefixText;
  final Widget? prefixIcon;
  final Widget? suffixIcon;
  final String? helperText;
  final String? errorText;
  final int maxLines;
  final int? minLines;
  final int? maxLength;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final List<TextInputFormatter>? inputFormatters;
  final ValueChanged<String>? onChanged;
  final ValueChanged<String>? onSubmitted;
  final VoidCallback? onTap;
  final bool obscureText;
  final bool readOnly;
  final bool autofocus;
  final bool enabled;
  final bool autocorrect;
  final TextStyle? style;
  final TextAlign textAlign;
  final EdgeInsetsGeometry? scrollPadding;

  @override
  Widget build(BuildContext context) {
    final resources = FluentTheme.of(context).resources;
    final field = TextBox(
      controller: controller,
      focusNode: focusNode,
      placeholder: placeholder,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
      prefix: prefixText == null && prefixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(start: 10),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (prefixIcon != null) prefixIcon!,
                  if (prefixText != null)
                    Padding(
                      padding:
                          const EdgeInsetsDirectional.only(start: 2, end: 4),
                      child: Text(prefixText!),
                    ),
                ],
              ),
            ),
      suffix: suffixIcon == null
          ? null
          : Padding(
              padding: const EdgeInsetsDirectional.only(end: 6),
              child: suffixIcon,
            ),
      maxLines: maxLines,
      minLines: minLines,
      maxLength: maxLength,
      keyboardType: keyboardType,
      textCapitalization: textCapitalization,
      inputFormatters: inputFormatters,
      onChanged: onChanged,
      onSubmitted: onSubmitted,
      onTap: onTap,
      obscureText: obscureText,
      readOnly: readOnly,
      autofocus: autofocus,
      enabled: enabled,
      autocorrect: autocorrect,
      style: style,
      textAlign: textAlign,
      scrollPadding: scrollPadding ?? const EdgeInsetsDirectional.all(20),
    );
    if (label == null && helperText == null && errorText == null) return field;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        if (label != null) ...[
          Text(
            label!,
            style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 4),
        ],
        field,
        if (helperText != null) ...[
          const SizedBox(height: 4),
          Text(
            helperText!,
            style: TextStyle(
              fontSize: 11,
              color: resources.textFillColorSecondary,
            ),
          ),
        ],
        if (errorText != null) ...[
          const SizedBox(height: 4),
          Text(
            errorText!,
            style: TextStyle(
              fontSize: 11,
              color: FluentTheme.of(context).resources.systemFillColorCritical,
            ),
          ),
        ],
      ],
    );
  }
}
