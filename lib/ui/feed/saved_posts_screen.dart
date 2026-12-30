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
        builder: (_) =>
            PostDetailScreen(postId: post['post_id'] as int, initial: post),
      ),
    );
    if (mounted) await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    return AppScaffold(
      appBar: AppBar(
        leading: Tooltip(
          message: FluentLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(FluentIcons.back, size: 18),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        title: Text(
          UiText.t(context, 'Post disimpan'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        actions: [
          Tooltip(
            message: UiText.t(context, 'Muat ulang'),
            child: IconButton(
              icon: const Icon(FluentIcons.refresh, size: 18),
              onPressed: _loading ? null : _load,
            ),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: ProgressRing())
          : _posts.isEmpty
          ? Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ExcludeSemantics(
                      child: Icon(
                        FluentIcons.single_bookmark,
                        size: 36,
                        color: muted,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      UiText.t(context, 'Belum ada post disimpan'),
                      textAlign: TextAlign.center,
                      style: TextStyle(fontSize: 13, color: muted),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.only(bottom: 12),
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
                  contentPadding: const EdgeInsetsDirectional.only(
                    start: 12,
                    end: 8,
                    top: 7,
                    bottom: 7,
                  ),
                  title: Text(
                    '${account['display_name'] ?? ''}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  subtitle: Text(
                    '${post['caption'] ?? ''}'.trim().isEmpty
                        ? UiText.t(context, 'Post')
                        : '${post['caption']}',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(fontSize: 12, height: 1.3, color: muted),
                  ),
                  trailing: Icon(
                    FluentIcons.chevron_right,
                    size: 14,
                    color: muted,
                  ),
                  onPressed: () => _open(post),
                );
              },
            ),
    );
  }
}
