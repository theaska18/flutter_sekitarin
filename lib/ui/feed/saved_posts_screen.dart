import 'package:fluent_ui/fluent_ui.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../widgets/fluent/app_scaffold.dart';
import 'post_detail_screen.dart';

/// Posts bookmarked on this device.
class SavedPostsScreen extends StatefulWidget {
  const SavedPostsScreen({super.key});

  @override
  State<SavedPostsScreen> createState() => _SavedPostsScreenState();
}

class _SavedPostsScreenState extends State<SavedPostsScreen> {
  bool _loading = true;
  List<Map<String, dynamic>> _posts = [];

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (mounted && !_loading) setState(() => _loading = true);
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList('saved_posts') ?? const <String>[])
        .map(int.tryParse)
        .whereType<int>()
        .toList();
    if (!mounted) return;
    final api = context.read<AuthStore>().api;
    final posts = <Map<String, dynamic>>[];
    for (final id in ids.reversed) {
      try {
        final data = await api.get('posts/$id');
        final post = data is Map ? data['post'] : null;
        if (post is Map) {
          posts.add(Map<String, dynamic>.from(post));
        }
      } catch (_) {
        // Deleted/unavailable posts are skipped.
      }
    }
    if (!mounted) return;
    setState(() {
      _posts = posts;
      _loading = false;
    });
  }

  Future<void> _open(Map<String, dynamic> post) async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => PostDetailScreen(
          postId: post['post_id'] as int,
          initial: post,
        ),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(UiText.t(context, 'Post disimpan')),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              icon: const Icon(FluentIcons.refresh),
              onPressed: _loading ? null : _load,
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _posts.isEmpty
              ? Center(
                  child: Text(UiText.t(context, 'Belum ada post disimpan')))
              : ListView.separated(
                  itemCount: _posts.length,
                  separatorBuilder: (_, __) => const Divider(),
                  itemBuilder: (context, index) {
                    final post = _posts[index];
                    final account = post['account'] is Map
                        ? Map<String, dynamic>.from(post['account'] as Map)
                        : <String, dynamic>{};
                    return ListTile(
                      margin: EdgeInsets.zero,
                      shape: const RoundedRectangleBorder(),
                      contentPadding: const EdgeInsets.symmetric(horizontal: 12),
                      title: Text(
                        '${account['display_name'] ?? ''}',
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                      subtitle: Text(
                        '${post['caption'] ?? ''}'.trim().isEmpty
                            ? UiText.t(context, 'Post')
                            : '${post['caption']}',
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                      ),
                      trailing: const Icon(FluentIcons.chevron_right),
                      onPressed: () => _open(post),
                    );
                  },
                ),
    );
  }
}
