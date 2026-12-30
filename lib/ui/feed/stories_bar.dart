import 'dart:async';

import 'package:fluent_ui/fluent_ui.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../state/auth_store.dart';
import '../common.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/app_network_image.dart';
import '../widgets/video_attachment.dart';
import '../theme.dart';
import '../widgets/app_dialog.dart';
import '../widgets/fluent/app_dialogs.dart';
import '../widgets/fluent/app_messenger.dart';
import '../widgets/fluent/app_scaffold.dart';

/// Horizontal stories bar shown at the top of the Feed.
class StoriesBar extends StatefulWidget {
  const StoriesBar({super.key, this.onChanged});

  final VoidCallback? onChanged;

  @override
  State<StoriesBar> createState() => _StoriesBarState();
}

class _StoriesBarState extends State<StoriesBar> {
  List<Map<String, dynamic>> _stories = [];
  List<Map<String, dynamic>> _highlights = [];
  bool _loading = true;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _load();
    _loadHighlights();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get('stories');
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      if (!mounted) return;
      setState(() {
        _stories = rows;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _loadHighlights() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'stories/highlights',
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
                .whereType<Map>()
                .map((e) => Map<String, dynamic>.from(e))
                .toList()
          : <Map<String, dynamic>>[];
      if (mounted) setState(() => _highlights = rows);
    } catch (_) {}
  }

  void _openHighlight(Map<String, dynamic> highlight) {
    final items = highlight['items'] is List
        ? (highlight['items'] as List).whereType<Map>().map((e) {
            final item = Map<String, dynamic>.from(e);
            return <String, dynamic>{
              ...item,
              'account_id': highlight['account_id'],
              'account': highlight['account'],
              'is_mine': highlight['is_mine'],
            };
          }).toList()
        : <Map<String, dynamic>>[];
    if (items.isEmpty) return;
    Navigator.of(context)
        .push(
          FluentPageRoute<void>(
            builder: (_) => StoryViewerScreen(
              stories: items,
              onChanged: () {
                _load();
                _loadHighlights();
              },
            ),
          ),
        )
        .then((_) => _loadHighlights());
  }

  List<Map<String, dynamic>> _byAccount(int accountId) {
    final list = _stories.where((s) => s['account_id'] == accountId).toList();
    list.sort((a, b) => '${a['created_at']}'.compareTo('${b['created_at']}'));
    return list;
  }

  List<int> get _accountIds {
    final seen = <int>[];
    for (final story in _stories) {
      final id = story['account_id'];
      if (id is int && !seen.contains(id)) seen.add(id);
    }
    // Own accounts first.
    seen.sort((a, b) {
      final am = _byAccount(a).any((s) => s['is_mine'] == true) ? 0 : 1;
      final bm = _byAccount(b).any((s) => s['is_mine'] == true) ? 0 : 1;
      return am.compareTo(bm);
    });
    return seen;
  }

  Future<void> _addStory() async {
    if (_busy) return;
    final type = await showAppSheet<String>(
      context: context,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.symmetric(vertical: 6),
        children: [
          ListTile(
            contentPadding: const EdgeInsetsDirectional.only(
              start: 16,
              end: 12,
            ),
            leading: const Icon(FluentIcons.photo_collection, size: 18),
            title: Text(
              UiText.t(sheetContext, 'Foto'),
              style: const TextStyle(fontSize: 13),
            ),
            onPressed: () => Navigator.of(sheetContext).pop('photo'),
          ),
          ListTile(
            contentPadding: const EdgeInsetsDirectional.only(
              start: 16,
              end: 12,
            ),
            leading: const Icon(FluentIcons.video, size: 18),
            title: Text(
              UiText.t(sheetContext, 'Video'),
              style: const TextStyle(fontSize: 13),
            ),
            onPressed: () => Navigator.of(sheetContext).pop('video'),
          ),
        ],
      ),
    );
    if (type == null || !mounted) return;
    XFile? picked;
    if (type == 'video') {
      picked = await ImagePicker().pickVideo(
        source: ImageSource.gallery,
        maxDuration: const Duration(seconds: 30),
      );
    } else {
      picked = await ImagePicker().pickImage(
        source: ImageSource.gallery,
        imageQuality: 82,
        maxWidth: 1600,
      );
    }
    if (picked == null || !mounted) return;
    setState(() => _busy = true);
    try {
      final api = context.read<AuthStore>().api;
      final media = await api.uploadBytes(
        'media',
        bytes: await picked.readAsBytes(),
        filename: picked.name,
        purpose: 'story',
      );
      final payload = media['media'];
      final mediaId = payload is Map ? payload['media_id'] as int? : null;
      if (!mounted) return;
      if (mediaId == null) throw Exception(UiText.t(context, 'Upload gagal.'));
      await api.post('stories', {'media_id': mediaId});
      await _load();
      widget.onChanged?.call();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _openAccount(int accountId) {
    final stories = _byAccount(accountId);
    if (stories.isEmpty) return;
    Navigator.of(context)
        .push(
          FluentPageRoute<void>(
            builder: (_) =>
                StoryViewerScreen(stories: stories, onChanged: _load),
          ),
        )
        .then((_) => _load());
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.defaultBrushFor(theme.brightness);
    final surfaceHigh = theme.resources.cardBackgroundFillColorSecondary;
    final outlineVariant = theme.resources.dividerStrokeColorDefault;
    final muted = theme.resources.textFillColorSecondary;
    if (_loading) {
      return SizedBox(
        height: 78,
        child: ListView.separated(
          scrollDirection: Axis.horizontal,
          physics: const NeverScrollableScrollPhysics(),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          itemCount: 5,
          separatorBuilder: (_, __) => const SizedBox(width: 8),
          itemBuilder: (_, __) => SizedBox(
            width: 56,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 46,
                  height: 46,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: surfaceHigh,
                  ),
                ),
                const SizedBox(height: 6),
                Container(
                  width: 40,
                  height: 8,
                  decoration: BoxDecoration(
                    color: surfaceHigh,
                    borderRadius: BorderRadius.circular(4),
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }
    final ids = _accountIds;
    return SizedBox(
      height: 78,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 2),
        children: [
          _storyTile(
            context,
            label: UiText.t(context, 'Story Anda'),
            onTap: _addStory,
            avatar: Container(
              width: 46,
              height: 46,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: surfaceHigh,
                border: Border.all(color: outlineVariant),
              ),
              child: _busy
                  ? const Padding(
                      padding: EdgeInsets.all(14),
                      child: ProgressRing(strokeWidth: 2),
                    )
                  : Icon(FluentIcons.add, color: accent, size: 22),
            ),
            showAddBadge: true,
          ),
          for (final highlight in _highlights)
            Builder(
              builder: (context) {
                final account = highlight['account'] is Map
                    ? Map<String, dynamic>.from(highlight['account'] as Map)
                    : <String, dynamic>{};
                final coverId = highlight['cover_media_id'];
                return _storyTile(
                  context,
                  label: '${highlight['title'] ?? ''}',
                  onTap: () => _openHighlight(highlight),
                  avatar: Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [context.sekitar.accent, context.sekitar.info],
                      ),
                    ),
                    child: ClipOval(
                      child: SizedBox(
                        width: 41,
                        height: 41,
                        child: coverId is int
                            ? AppNetworkImage(
                                url: AppConfig.absoluteUrl(
                                  '/api/v1/media/$coverId',
                                ),
                                headers: null,
                                fit: BoxFit.cover,
                                lowQuality: true,
                                thumbnailWidth: 120,
                                showProgress: false,
                              )
                            : ColoredBox(
                                color: surfaceHigh,
                                child: Icon(
                                  FluentIcons.favorite_star,
                                  size: 20,
                                  color: account['type_code'] == null
                                      ? muted
                                      : accent,
                                ),
                              ),
                      ),
                    ),
                  ),
                  showAddBadge: false,
                );
              },
            ),
          for (final id in ids)
            Builder(
              builder: (context) {
                final stories = _byAccount(id);
                final first = stories.first;
                final account = first['account'] is Map
                    ? Map<String, dynamic>.from(first['account'] as Map)
                    : <String, dynamic>{};
                final allViewed = stories.every((s) => s['viewed'] == true);
                final name = '${account['display_name'] ?? ''}';
                return _storyTile(
                  context,
                  label: name.isEmpty ? 'Story' : name,
                  onTap: () => _openAccount(id),
                  avatar: Container(
                    padding: const EdgeInsets.all(2.5),
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: allViewed
                            ? [outlineVariant, outlineVariant]
                            : [
                                context.sekitar.warningBright,
                                context.sekitar.accent,
                              ],
                      ),
                    ),
                    child: AccountTypeAvatar(
                      account: account,
                      radius: 20,
                      persist: false,
                    ),
                  ),
                  showAddBadge: false,
                );
              },
            ),
        ],
      ),
    );
  }

  Widget _storyTile(
    BuildContext context, {
    required String label,
    required VoidCallback onTap,
    required Widget avatar,
    required bool showAddBadge,
  }) {
    final theme = FluentTheme.of(context);
    final accent = theme.accentColor.defaultBrushFor(theme.brightness);
    return Semantics(
      button: true,
      label: label,
      excludeSemantics: true,
      onTap: onTap,
      child: HoverButton(
        onPressed: onTap,
        builder: (context, states) => SizedBox(
          width: 64,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Stack(
                clipBehavior: Clip.none,
                children: [
                  avatar,
                  if (showAddBadge)
                    Positioned(
                      right: -1,
                      bottom: -1,
                      child: Container(
                        width: 17,
                        height: 17,
                        decoration: BoxDecoration(
                          color: accent,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: theme.micaBackgroundColor,
                            width: 1.5,
                          ),
                        ),
                        child: const Icon(
                          FluentIcons.add,
                          color: Colors.white,
                          size: 11,
                        ),
                      ),
                    ),
                ],
              ),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 10.5),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Full-screen story viewer with progress bars and auto-advance.
class StoryViewerScreen extends StatefulWidget {
  const StoryViewerScreen({super.key, required this.stories, this.onChanged});

  final List<Map<String, dynamic>> stories;
  final VoidCallback? onChanged;

  @override
  State<StoryViewerScreen> createState() => _StoryViewerScreenState();
}

class _StoryViewerScreenState extends State<StoryViewerScreen> {
  int _index = 0;
  Timer? _timer;
  final Set<int> _viewed = {};
  final TextEditingController _reply = TextEditingController();
  bool _sendingReply = false;

  @override
  void initState() {
    super.initState();
    _startCurrent();
  }

  @override
  void dispose() {
    _timer?.cancel();
    _reply.dispose();
    super.dispose();
  }

  Map<String, dynamic> get _story => widget.stories[_index];

  bool get _isVideo => '${_story['mime'] ?? ''}'.startsWith('video/');

  void _startCurrent() {
    _timer?.cancel();
    final id = _story['story_id'];
    if (id is int && !_viewed.contains(id)) {
      _viewed.add(id);
      unawaited(
        context
            .read<AuthStore>()
            .api
            .post('stories/$id/view', const {})
            .catchError((_) => <String, dynamic>{}),
      );
    }
    if (!_isVideo) {
      _timer = Timer(const Duration(seconds: 5), _next);
    }
  }

  void _next() {
    if (_index + 1 >= widget.stories.length) {
      widget.onChanged?.call();
      if (mounted) Navigator.of(context).maybePop();
      return;
    }
    setState(() => _index++);
    _startCurrent();
  }

  void _previous() {
    if (_index <= 0) return;
    setState(() => _index--);
    _startCurrent();
  }

  Future<void> _saveHighlight() async {
    final storyId = _story['story_id'];
    if (storyId is! int) return;
    final controller = TextEditingController(
      text: UiText.t(context, 'Sorotan'),
    );
    final title = await showAppDialog<String>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Simpan ke sorotan')),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              UiText.t(dialogContext, 'Nama sorotan'),
              style: const TextStyle(fontSize: 12),
            ),
            const SizedBox(height: 4),
            TextBox(controller: controller, autofocus: true, maxLength: 80),
          ],
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogContext).pop(controller.text.trim()),
            child: Text(UiText.t(dialogContext, 'Simpan')),
          ),
        ],
      ),
    );
    await Future<void>.delayed(const Duration(milliseconds: 250));
    controller.dispose();
    if (title == null || title.isEmpty || !mounted) return;
    try {
      await context.read<AuthStore>().api.post('stories/$storyId/highlight', {
        'title': title,
      });
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Disimpan ke sorotan.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _sendReply() async {
    final text = _reply.text.trim();
    if (text.isEmpty || _sendingReply) return;
    final story = _story;
    final accountId = story['account_id'];
    if (accountId is! int) return;
    setState(() => _sendingReply = true);
    try {
      final auth = context.read<AuthStore>();
      final api = auth.api;
      int? personalId;
      for (final account in auth.accounts) {
        if ('${account['type_code'] ?? ''}' == 'personal') {
          personalId = account['account_id'] as int?;
          break;
        }
      }
      final conversationData = await api.post('conversations', {
        'type': 'direct',
        'account_id': accountId,
        if (personalId != null) 'my_account_id': personalId,
      });
      if (!mounted) return;
      final conversation = conversationData['conversation'];
      if (conversation is! Map) {
        throw Exception(UiText.t(context, 'Gagal membuat percakapan.'));
      }
      final convMap = Map<String, dynamic>.from(conversation);
      final conversationId = convMap['conversation_id'];
      if (conversationId is! int) {
        throw Exception(UiText.t(context, 'Gagal membuat percakapan.'));
      }
      await api.post('conversations/$conversationId/messages', {
        'type': 'text',
        'body': 'Membalas story: $text',
      }, '${convMap['my_account_id'] ?? personalId ?? accountId}');
      _reply.clear();
      if (mounted) {
        showAppToast(context, UiText.t(context, 'Balasan story terkirim.'));
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _sendingReply = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final story = _story;
    final account = story['account'] is Map
        ? Map<String, dynamic>.from(story['account'] as Map)
        : <String, dynamic>{};
    final url = AppConfig.absoluteUrl('/api/v1/media/${story['media_id']}');
    return AppScaffold(
      backgroundColor: Colors.black,
      body: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            GestureDetector(
              onTapUp: (details) {
                final width = MediaQuery.sizeOf(context).width;
                if (details.localPosition.dx < width * 0.3) {
                  _previous();
                } else {
                  _next();
                }
              },
              child: _isVideo
                  ? Center(
                      child: VideoAttachment(
                        key: ValueKey('story-video-${story['story_id']}'),
                        url: url,
                        autoPlay: true,
                        showControls: false,
                        fit: BoxFit.contain,
                      ),
                    )
                  : AppNetworkImage(
                      key: ValueKey('story-image-${story['story_id']}'),
                      url: url,
                      fit: BoxFit.contain,
                      lowQuality: false,
                    ),
            ),
            Positioned(
              top: 8,
              left: 8,
              right: 8,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      for (var i = 0; i < widget.stories.length; i++)
                        Expanded(
                          child: Container(
                            height: 2.5,
                            margin: const EdgeInsets.symmetric(horizontal: 2),
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(2),
                              color: i <= _index
                                  ? Colors.white
                                  : Colors.white.withValues(alpha: 0.35),
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      AccountTypeAvatar(
                        account: account,
                        radius: 16,
                        persist: false,
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${account['display_name'] ?? ''}',
                              style: const TextStyle(
                                color: Colors.white,
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                              ),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            Text(
                              '@${account['handle'] ?? ''} · ${timeAgo('${story['created_at'] ?? ''}')}',
                              style: TextStyle(
                                color: Colors.white.withValues(alpha: 0.7),
                                fontSize: 10.5,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (story['is_mine'] == true)
                        Tooltip(
                          message: UiText.t(context, 'Simpan ke sorotan'),
                          child: IconButton(
                            onPressed: _saveHighlight,
                            icon: const Icon(
                              FluentIcons.single_bookmark,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                        ),
                      Tooltip(
                        message: UiText.t(context, 'Tutup'),
                        child: IconButton(
                          onPressed: () {
                            widget.onChanged?.call();
                            Navigator.of(context).maybePop();
                          },
                          icon: const Icon(
                            FluentIcons.cancel,
                            color: Colors.white,
                            size: 18,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            if ('${story['caption'] ?? ''}'.trim().isNotEmpty)
              Positioned(
                left: 16,
                right: 16,
                bottom: story['is_mine'] == true ? 24 : 76,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 8,
                  ),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.54),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    '${story['caption']}',
                    style: const TextStyle(color: Colors.white, fontSize: 13),
                  ),
                ),
              ),
            if (story['is_mine'] != true)
              Positioned(
                left: 12,
                right: 12,
                bottom: 14,
                child: Row(
                  children: [
                    Expanded(
                      child: TextBox(
                        controller: _reply,
                        style: const TextStyle(color: Colors.white),
                        placeholder: UiText.t(context, 'Balas story…'),
                        placeholderStyle: TextStyle(
                          color: Colors.white.withValues(alpha: 0.7),
                        ),
                        decoration: WidgetStatePropertyAll(
                          BoxDecoration(
                            color: Colors.black.withValues(alpha: 0.54),
                            borderRadius: BorderRadius.circular(24),
                            border: Border.all(color: Colors.transparent),
                          ),
                        ),
                        onSubmitted: (_) => _sendReply(),
                      ),
                    ),
                    const SizedBox(width: 8),
                    ValueListenableBuilder<TextEditingValue>(
                      valueListenable: _reply,
                      builder: (context, value, _) {
                        final canSend =
                            value.text.trim().isNotEmpty && !_sendingReply;
                        return SizedBox(
                          width: 40,
                          height: 40,
                          child: IconButton(
                            onPressed: canSend ? _sendReply : null,
                            style: ButtonStyle(
                              backgroundColor: WidgetStatePropertyAll(
                                Colors.white.withValues(
                                  alpha: canSend ? 0.22 : 0.08,
                                ),
                              ),
                              foregroundColor: WidgetStatePropertyAll(
                                Colors.white.withValues(
                                  alpha: canSend ? 1 : 0.45,
                                ),
                              ),
                              shape: WidgetStatePropertyAll(
                                RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(4),
                                ),
                              ),
                              padding: const WidgetStatePropertyAll(
                                EdgeInsets.zero,
                              ),
                            ),
                            icon: _sendingReply
                                ? const SizedBox(
                                    width: 18,
                                    height: 18,
                                    child: ProgressRing(
                                      strokeWidth: 2,
                                      activeColor: Colors.white,
                                    ),
                                  )
                                : const Icon(FluentIcons.send, size: 17),
                          ),
                        );
                      },
                    ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
