import 'package:flutter/material.dart';
import 'package:provider/provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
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
    final prefs = await SharedPreferences.getInstance();
    final ids = (prefs.getStringList('saved_posts') ?? const <String>[])
        .map(int.tryParse)
        .whereType<int>()
        .toList();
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
      MaterialPageRoute<void>(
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
    return Scaffold(
      appBar: AppBar(title: Text(UiText.t(context, 'Post disimpan'))),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _posts.isEmpty
              ? Center(
                  child: Text(UiText.t(context, 'Belum ada post disimpan')))
              : RefreshIndicator(
                  onRefresh: _load,
                  child: ListView.separated(
                    itemCount: _posts.length,
                    separatorBuilder: (_, __) => const Divider(height: 1),
                    itemBuilder: (context, index) {
                      final post = _posts[index];
                      final account = post['account'] is Map
                          ? Map<String, dynamic>.from(post['account'] as Map)
                          : <String, dynamic>{};
                      return ListTile(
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
                        trailing: const Icon(Icons.chevron_right),
                        onTap: () => _open(post),
                      );
                    },
                  ),
                ),
    );
  }
}
