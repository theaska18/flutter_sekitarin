import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_staggered_grid_view/flutter_staggered_grid_view.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/code_block_parser.dart';
import '../../services/e2ee_service.dart';
import '../../services/link_preview_service.dart';
import '../common.dart';
import '../theme.dart';
import '../widgets/app_network_image.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/link_preview_card.dart';
import '../widgets/code_block_card.dart';
import 'voice_note_bubble.dart';
import 'e2ee_image.dart';


/// Modal list of every pinned message in a conversation. Each row renders a
/// rich, type-aware preview (photo, voice note, poll, location, order, code,
/// link, contact, …) and adapts to portrait (single column) and landscape
/// (two-column masonry grid).
class PinnedMessagesSheet extends StatefulWidget {
  const PinnedMessagesSheet({
    super.key,
    required this.messages,
    required this.onUnpin,
    required this.onUnpinAll,
    this.onVotePoll,
    this.contactAccounts = const {},
    this.resolvedContacts = const {},
    this.onLookupContact,
    this.onAddContact,
    this.onOpenLocation,
    this.currentUserId,
    this.currentUserAvatarMediaId,
    this.peerAccountId,
    this.peerAvatarMediaId,
    this.token,
  });

  final List<Map<String, dynamic>> messages;

  /// Returns true when the message was really unpinned on the server.
  final Future<bool> Function(int messageId) onUnpin;

  /// Returns true when every pinned message was removed.
  final Future<bool> Function() onUnpinAll;

  /// Submits a poll vote (option indexes) and returns the updated poll.
  final Future<Map<String, dynamic>?> Function(
    int messageId,
    List<int> options,
  )? onVotePoll;

  /// Saved contacts keyed by lowercase handle.
  final Map<String, Map<String, dynamic>> contactAccounts;

  /// Resolved (not yet saved) accounts keyed by lowercase handle.
  final Map<String, Map<String, dynamic>> resolvedContacts;

  final Future<Map<String, dynamic>?> Function(String handle)? onLookupContact;
  final Future<bool> Function(String handle, Map<String, dynamic> account)?
      onAddContact;

  /// Opens the shared-location preview map.
  final void Function(Map<String, dynamic> location)? onOpenLocation;

  final int? currentUserId;
  final int? currentUserAvatarMediaId;
  final int? peerAccountId;
  final int? peerAvatarMediaId;

  final String? token;

  @override
  State<PinnedMessagesSheet> createState() => _PinnedMessagesSheetState();
}

class _PinnedMessagesSheetState extends State<PinnedMessagesSheet> {
  late List<Map<String, dynamic>> _items;
  final Set<int> _busy = <int>{};
  final Set<int> _voting = <int>{};
  bool _clearing = false;

  @override
  void initState() {
    super.initState();
    _items = List<Map<String, dynamic>>.from(widget.messages);
  }

  @override
  void didUpdateWidget(covariant PinnedMessagesSheet oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.messages, widget.messages)) {
      _items = List<Map<String, dynamic>>.from(widget.messages);
    }
  }

  Future<void> _unpin(Map<String, dynamic> item) async {
    final id = item['message_id'];
    if (id is! int || _busy.contains(id)) return;
    setState(() => _busy.add(id));
    final ok = await widget.onUnpin(id);
    if (!mounted) return;
    setState(() {
      _busy.remove(id);
      if (ok) {
        _items.removeWhere((row) => row['message_id'] == id);
      }
    });
  }

  Future<void> _vote(Map<String, dynamic> item, int optionIndex) async {
    final poll = item['poll'];
    final id = item['message_id'];
    final submit = widget.onVotePoll;
    if (poll is! Map || id is! int || submit == null || _voting.contains(id)) {
      return;
    }
    final multiple = poll['multiple'] == true;
    final current = (poll['my_votes'] as List? ?? const [])
        .whereType<num>()
        .map((value) => value.toInt())
        .toList();
    final next = <int>[];
    if (multiple) {
      next.addAll(current);
      if (next.contains(optionIndex)) {
        next.remove(optionIndex);
      } else {
        next.add(optionIndex);
      }
    } else {
      next.add(optionIndex);
    }
    setState(() => _voting.add(id));
    final updated = await submit(id, next);
    if (!mounted) return;
    setState(() {
      _voting.remove(id);
      if (updated != null) {
        item['poll'] = Map<String, dynamic>.from(updated);
      }
    });
  }

  Future<void> _unpinAll() async {
    if (_clearing || _items.isEmpty) return;
    setState(() => _clearing = true);
    final ok = await widget.onUnpinAll();
    if (!mounted) return;
    setState(() {
      _clearing = false;
      if (ok) _items.clear();
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final scheme = context.sekitar;
    final accent = theme.accentColor.normal;
    final secondary = theme.resources.textFillColorSecondary;
    final size = MediaQuery.sizeOf(context);
    final landscape = size.width > size.height;
    final sheetHeight = size.height * (landscape ? 0.88 : 0.72);

    return SafeArea(
      top: false,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: sheetHeight),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Padding(
              padding: EdgeInsets.only(top: landscape ? 5 : 7, bottom: 3),
              child: Center(
                child: Container(
                  width: 36,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.resources.dividerStrokeColorDefault,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(12, 2, 8, landscape ? 5 : 7),
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final tight = constraints.maxWidth < 370;
                  return Row(
                    children: [
                      Container(
                        width: 30,
                        height: 30,
                        decoration: BoxDecoration(
                          color: accent.withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(FluentIcons.pinned, size: 16, color: accent),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Row(
                          children: [
                            Flexible(
                              child: Text(
                                UiText.t(context, 'Pesan disematkan'),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TextStyle(
                                  fontSize: 15.5,
                                  fontWeight: FontWeight.w600,
                                  height: 1.2,
                                  color: theme.resources.textFillColorPrimary,
                                ),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 7,
                                vertical: 2,
                              ),
                              decoration: BoxDecoration(
                                color: accent.withValues(alpha: 0.12),
                                borderRadius: BorderRadius.circular(6),
                              ),
                              child: Text(
                                '${_items.length}',
                                style: TextStyle(
                                  fontSize: 11,
                                  fontWeight: FontWeight.w700,
                                  color: accent,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (_items.isNotEmpty) ...[
                        const SizedBox(width: 6),
                        if (tight)
                          Tooltip(
                            message: UiText.t(context, 'Lepas semua'),
                            child: SizedBox(
                              width: 32,
                              height: 32,
                              child: IconButton(
                                onPressed: _clearing ? null : _unpinAll,
                                style: const ButtonStyle(
                                  padding: WidgetStatePropertyAll(
                                    EdgeInsets.zero,
                                  ),
                                ),
                                icon: Icon(
                                  FluentIcons.unpin,
                                  size: 15,
                                  color: scheme.danger,
                                ),
                              ),
                            ),
                          )
                        else
                          SizedBox(
                            height: 32,
                            child: Button(
                              onPressed: _clearing ? null : _unpinAll,
                              style: ButtonStyle(
                                padding: const WidgetStatePropertyAll(
                                  EdgeInsets.symmetric(horizontal: 9),
                                ),
                                shape: WidgetStatePropertyAll(
                                  RoundedRectangleBorder(
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Icon(
                                    FluentIcons.unpin,
                                    size: 13,
                                    color: scheme.danger,
                                  ),
                                  const SizedBox(width: 5),
                                  Text(
                                    UiText.t(context, 'Lepas semua'),
                                    style: TextStyle(
                                      fontSize: 11.5,
                                      fontWeight: FontWeight.w600,
                                      color: scheme.danger,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                      ],
                      const SizedBox(width: 2),
                      SizedBox(
                        width: 32,
                        height: 32,
                        child: Tooltip(
                          message: UiText.t(context, 'Tutup'),
                          child: IconButton(
                            onPressed: () => Navigator.of(context).pop(),
                            style: const ButtonStyle(
                              padding: WidgetStatePropertyAll(EdgeInsets.zero),
                            ),
                            icon: Icon(
                              FluentIcons.chrome_close,
                              size: 17,
                              color: secondary,
                            ),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
            Container(
              height: 0.6,
              color: theme.resources.dividerStrokeColorDefault
                  .withValues(alpha: 0.6),
            ),
            Flexible(
              child: _items.isEmpty
                  ? const _EmptyPinned()
                  : LayoutBuilder(
                      builder: (context, constraints) {
                        final columns = constraints.maxWidth >= 560 ? 2 : 1;
                        if (columns == 1) {
                          return ListView.separated(
                            shrinkWrap: true,
                            padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
                            itemCount: _items.length,
                            separatorBuilder: (_, __) => const SizedBox(height: 8),
                            itemBuilder: (context, index) {
                              final item = _items[index];
                              final id = item['message_id'];
                              return _PinnedMessageCard(
                                message: item,
                                token: widget.token,
                                busy: id is int && _busy.contains(id),
                                voting: id is int && _voting.contains(id),
                                onUnpin: () => _unpin(item),
                                onVote: widget.onVotePoll == null
                                    ? null
                                    : (index) => _vote(item, index),
                                contactAccounts: widget.contactAccounts,
                                resolvedContacts: widget.resolvedContacts,
                                onLookupContact: widget.onLookupContact,
                                onAddContact: widget.onAddContact,
                                onOpenLocation: widget.onOpenLocation,
                                currentUserId: widget.currentUserId,
                                currentUserAvatarMediaId:
                                    widget.currentUserAvatarMediaId,
                                peerAccountId: widget.peerAccountId,
                                peerAvatarMediaId: widget.peerAvatarMediaId,
                              );
                            },
                          );
                        }
                        return MasonryGridView.count(
                          shrinkWrap: true,
                          crossAxisCount: columns,
                          mainAxisSpacing: 8,
                          crossAxisSpacing: 8,
                          padding: const EdgeInsets.fromLTRB(10, 10, 10, 16),
                          itemCount: _items.length,
                          itemBuilder: (context, index) {
                            final item = _items[index];
                            final id = item['message_id'];
                            return _PinnedMessageCard(
                              message: item,
                              token: widget.token,
                              busy: id is int && _busy.contains(id),
                              voting: id is int && _voting.contains(id),
                              onUnpin: () => _unpin(item),
                              onVote: widget.onVotePoll == null
                                  ? null
                                  : (index) => _vote(item, index),
                              contactAccounts: widget.contactAccounts,
                              resolvedContacts: widget.resolvedContacts,
                              onLookupContact: widget.onLookupContact,
                              onAddContact: widget.onAddContact,
                              onOpenLocation: widget.onOpenLocation,
                              currentUserId: widget.currentUserId,
                              currentUserAvatarMediaId:
                                  widget.currentUserAvatarMediaId,
                              peerAccountId: widget.peerAccountId,
                              peerAvatarMediaId: widget.peerAvatarMediaId,
                            );
                          },
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyPinned extends StatelessWidget {
  const _EmptyPinned();

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final secondary = theme.resources.textFillColorSecondary;
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(FluentIcons.pinned, size: 30, color: secondary),
            const SizedBox(height: 8),
            Text(
              UiText.t(context, 'Tidak ada pesan disematkan'),
              textAlign: TextAlign.center,
              style: TextStyle(fontSize: 13, color: secondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _PinnedMessageCard extends StatelessWidget {
  const _PinnedMessageCard({
    required this.message,
    required this.token,
    required this.busy,
    required this.voting,
    required this.onUnpin,
    this.onVote,
    required this.contactAccounts,
    required this.resolvedContacts,
    this.onLookupContact,
    this.onAddContact,
    this.onOpenLocation,
    this.currentUserId,
    this.currentUserAvatarMediaId,
    this.peerAccountId,
    this.peerAvatarMediaId,
  });

  final Map<String, dynamic> message;
  final String? token;
  final bool busy;
  final bool voting;
  final VoidCallback onUnpin;
  final ValueChanged<int>? onVote;
  final Map<String, Map<String, dynamic>> contactAccounts;
  final Map<String, Map<String, dynamic>> resolvedContacts;
  final Future<Map<String, dynamic>?> Function(String handle)? onLookupContact;
  final Future<bool> Function(String handle, Map<String, dynamic> account)?
      onAddContact;
  final void Function(Map<String, dynamic> location)? onOpenLocation;
  final int? currentUserId;
  final int? currentUserAvatarMediaId;
  final int? peerAccountId;
  final int? peerAvatarMediaId;

  String _initials(String name) {
    final clean = name.trim();
    if (clean.isEmpty) return '?';
    final parts = clean
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .toList();
    final buffer = StringBuffer();
    for (final part in parts) {
      final runes = part.runes;
      if (runes.isNotEmpty) {
        buffer.write(String.fromCharCode(runes.first).toUpperCase());
      }
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = theme.accentColor.normal;
    final primary = theme.resources.textFillColorPrimary;
    final secondary = theme.resources.textFillColorSecondary;
    final divider = theme.resources.dividerStrokeColorDefault;
    final sender = '${message['sender_name'] ?? ''}'.trim();
    final senderUserId = (message['sender_user_id'] as num?)?.toInt();
    final mine = currentUserId != null && senderUserId == currentUserId;
    final displaySender =
        mine ? UiText.t(context, 'Kamu') : (sender.isEmpty ? UiText.t(context, 'Pesan') : sender);
    final time = timeAgoShort(message['created_at']);
    int? avatarId = (message['sender_avatar_media_id'] as num?)?.toInt();
    if (avatarId == null) {
      if (mine) {
        avatarId = currentUserAvatarMediaId;
      } else {
        final senderAccountId = (message['sender_account_id'] as num?)?.toInt();
        if (senderAccountId != null && senderAccountId == peerAccountId) {
          avatarId = peerAvatarMediaId;
        }
      }
    }
    final headers = token == null || token!.isEmpty
        ? null
        : {'Authorization': 'Bearer $token'};
    final initialsAvatar = Container(
      width: 24,
      height: 24,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: accent.withValues(alpha: dark ? 0.20 : 0.12),
        shape: BoxShape.circle,
      ),
      child: Text(
        _initials(displaySender),
        style: TextStyle(
          fontSize: 9.5,
          fontWeight: FontWeight.w700,
          color: accent,
        ),
      ),
    );
    final avatar = ClipOval(
      child: SizedBox(
        width: 24,
        height: 24,
        child: Stack(
          alignment: Alignment.center,
          children: [
            initialsAvatar,
            if (avatarId != null)
              AppNetworkImage(
                url: AppConfig.absoluteUrl('/api/v1/media/$avatarId'),
                headers: headers,
                width: 24,
                height: 24,
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: 72,
                persist: false,
                showProgress: false,
                errorWidget: const SizedBox.shrink(),
              ),
          ],
        ),
      ),
    );

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: dark
            ? theme.resources.cardBackgroundFillColorDefault
            : theme.resources.cardBackgroundFillColorDefault,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: divider.withValues(alpha: dark ? 0.55 : 0.7),
          width: 0.6,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(10, 8, 6, 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                avatar,
                const SizedBox(width: 7),
                Expanded(
                  child: Text(
                    displaySender,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: primary,
                    ),
                  ),
                ),
                if (time.isNotEmpty)
                  Padding(
                    padding: const EdgeInsets.only(left: 6),
                    child: Text(
                      time,
                      maxLines: 1,
                      style: TextStyle(fontSize: 10.5, color: secondary),
                    ),
                  ),
                const SizedBox(width: 2),
                Tooltip(
                  message: UiText.t(context, 'Lepas sematan'),
                  child: SizedBox(
                    width: 28,
                    height: 28,
                    child: IconButton(
                      onPressed: busy ? null : onUnpin,
                      style: const ButtonStyle(
                        padding: WidgetStatePropertyAll(EdgeInsets.zero),
                      ),
                      icon: busy
                          ? SizedBox(
                              width: 12,
                              height: 12,
                              child: ProgressRing(strokeWidth: 1.5),
                            )
                          : Icon(
                              FluentIcons.unpin,
                              size: 14,
                              color: secondary,
                            ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            _PinnedPreview(
              message: message,
              token: token,
              voting: voting,
              onVote: onVote,
              contactAccounts: contactAccounts,
              resolvedContacts: resolvedContacts,
              onLookupContact: onLookupContact,
              onAddContact: onAddContact,
              onOpenLocation: onOpenLocation,
            ),
          ],
        ),
      ),
    );
  }
}

class _PinnedPreview extends StatelessWidget {
  const _PinnedPreview({
    required this.message,
    this.token,
    this.voting = false,
    this.onVote,
    required this.contactAccounts,
    required this.resolvedContacts,
    this.onLookupContact,
    this.onAddContact,
    this.onOpenLocation,
  });

  final Map<String, dynamic> message;
  final String? token;
  final bool voting;
  final ValueChanged<int>? onVote;
  final Map<String, Map<String, dynamic>> contactAccounts;
  final Map<String, Map<String, dynamic>> resolvedContacts;
  final Future<Map<String, dynamic>?> Function(String handle)? onLookupContact;
  final Future<bool> Function(String handle, Map<String, dynamic> account)?
      onAddContact;
  final void Function(Map<String, dynamic> location)? onOpenLocation;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final dark = theme.brightness == Brightness.dark;
    final accent = theme.accentColor.normal;
    final primary = theme.resources.textFillColorPrimary;
    final secondary = theme.resources.textFillColorSecondary;
    final danger = context.sekitar.danger;

    if (message['deleted_at'] != null) {
      return _italic(context, UiText.t(context, 'Pesan ini dihapus'));
    }

    final type = '${message['type'] ?? 'text'}';
    final mediaId = message['media_id'];
    final conversationId =
        (message['conversation_id'] as num?)?.toInt() ?? 0;
    final rawBody = '${message['body'] ?? ''}';

    switch (type) {
      case 'image':
        return _imagePreview(
          context,
          mediaId,
          label: UiText.t(context, 'Foto'),
          encrypted: E2eeService.isEncryptedMedia(rawBody),
          conversationId: conversationId,
          accent: accent,
          secondary: secondary,
        );
      case 'audio':
        return _audioPreview(
          context,
          mediaId: mediaId,
          rawBody: rawBody,
          conversationId: conversationId,
          accent: accent,
          secondary: secondary,
        );
      case 'file':
        final encrypted = E2eeService.isEncryptedMedia(rawBody);
        final name = E2eeService.mediaName(rawBody).trim();
        return _iconTextPreview(
          context,
          icon: encrypted ? FluentIcons.lock : FluentIcons.document,
          title: name.isEmpty ? UiText.t(context, 'File') : name,
          subtitle: UiText.t(context, 'File'),
          accent: accent,
          secondary: secondary,
        );
      case 'location':
        final location = message['location'];
        if (location is Map) {
          final raw = '${location['label'] ?? ''}'.trim();
          final lat = location['lat'];
          final lng = location['lng'];
          final fallback = lat != null && lng != null ? '$lat, $lng' : '';
          final label = raw.isNotEmpty ? raw : fallback;
          return _PinnedLocationCard(
            title: label.isEmpty ? UiText.t(context, 'Lokasi') : label,
            subtitle: label.isEmpty ? null : UiText.t(context, 'Lokasi'),
            accent: accent,
            secondary: secondary,
            onTap: onOpenLocation == null
                ? null
                : () => onOpenLocation!(
                      Map<String, dynamic>.from(location),
                    ),
          );
        }
        return _PinnedLocationCard(
          title: UiText.t(context, 'Lokasi'),
          accent: accent,
          secondary: secondary,
        );
      case 'poll':
        final poll = message['poll'];
        if (poll is Map) {
          return _pollPreview(
            context,
            poll,
            accent,
            primary,
            secondary,
            voting: voting,
            onVote: onVote,
          );
        }
        return _iconTextPreview(
          context,
          icon: FluentIcons.poll_results,
          title: messagePreview(message),
          accent: accent,
          secondary: secondary,
        );
      case 'order':
      case 'order_action':
      case 'broadcast_order':
      case 'call':
        final icon = messagePreviewIcon(message) ?? FluentIcons.receipt_check;
        return _iconTextPreview(
          context,
          icon: icon,
          title: messagePreview(message),
          accent: accent,
          secondary: secondary,
        );
    }

    if (type == 'text') {
      String? effective;
      if (E2eeService.isEncrypted(rawBody)) {
        effective = E2eeService.decryptSync(conversationId, rawBody);
      } else {
        effective = rawBody;
      }
      if (effective == null) {
        return Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(FluentIcons.lock, size: 14, color: secondary),
            const SizedBox(width: 6),
            Flexible(
              child: Text(
                UiText.t(context, 'Pesan terenkripsi'),
                style: TextStyle(
                  fontSize: 12.5,
                  fontStyle: FontStyle.italic,
                  color: secondary,
                ),
              ),
            ),
          ],
        );
      }
      return _textPreview(
        context,
        effective,
        accent: accent,
        primary: primary,
        secondary: secondary,
        dark: dark,
        danger: danger,
      );
    }

    return _iconTextPreview(
      context,
      icon: messagePreviewIcon(message) ?? FluentIcons.message,
      title: messagePreview(message),
      accent: accent,
      secondary: secondary,
    );
  }

  Widget _italic(BuildContext context, String text) {
    final theme = FluentTheme.of(context);
    return Text(
      text,
      style: TextStyle(
        fontSize: 12.5,
        fontStyle: FontStyle.italic,
        color: theme.resources.textFillColorSecondary,
      ),
    );
  }

  Widget _textPreview(
    BuildContext context,
    String effective, {
    required Color accent,
    required Color primary,
    required Color secondary,
    required bool dark,
    required Color danger,
  }) {
    if (effective.startsWith('sticker:')) {
      final sticker = effective.substring(8).trim();
      return Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            sticker,
            style: const TextStyle(fontSize: 30, height: 1.15),
          ),
          const SizedBox(width: 6),
          Text(
            UiText.t(context, 'Stiker'),
            style: TextStyle(fontSize: 10.5, color: secondary),
          ),
        ],
      );
    }
    if (effective.startsWith('gif:')) {
      final url = effective.substring(4).trim();
      return Row(
        children: [
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox(
              width: 96,
              height: 64,
              child: AppNetworkImage(
                url: url,
                fit: BoxFit.cover,
                lowQuality: true,
                thumbnailWidth: 220,
                persist: true,
                errorWidget: Center(
                  child: Icon(FluentIcons.gif, size: 20, color: secondary),
                ),
              ),
            ),
          ),
          const SizedBox(width: 8),
          Text('GIF', style: TextStyle(fontSize: 11, color: secondary)),
        ],
      );
    }
    final contact = parseContactCardBody(effective);
    if (contact != null) {
      final handleKey = contact['handle']!.toLowerCase();
      final saved = contactAccounts[handleKey];
      final resolved = resolvedContacts[handleKey];
      return _PinnedContactCard(
        key: ValueKey('pinned-contact-$handleKey'),
        name: contact['name']!,
        handle: contact['handle']!,
        account: saved ?? resolved,
        isContact: saved != null,
        token: token,
        accent: accent,
        primary: primary,
        secondary: secondary,
        dark: dark,
        onLookup: onLookupContact,
        onAdd: onAddContact,
      );
    }

    final segments = parseCodeSegments(effective);
    final hasCode = segments.any((segment) => segment.isCode);
    if (hasCode) {
      final parts = <Widget>[];
      for (final segment in segments) {
        if (segment.isCode) {
          parts.add(
            CodeBlockCard(
              code: segment.text,
              language: segment.language,
              color: primary,
              dark: dark,
            ),
          );
        } else if (segment.text.trim().isNotEmpty) {
          final preview = _linkOrPlain(
            context,
            segment.text.trim(),
            accent: accent,
            primary: primary,
            secondary: secondary,
            dark: dark,
            maxLines: 2,
          );
          parts.add(preview);
        }
      }
      return Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < parts.length; i++) ...[
            if (i > 0) const SizedBox(height: 6),
            parts[i],
          ],
        ],
      );
    }

    return _linkOrPlain(
      context,
      effective.trim(),
      accent: accent,
      primary: primary,
      secondary: secondary,
      dark: dark,
      maxLines: 3,
    );
  }

  Widget _linkOrPlain(
    BuildContext context,
    String text, {
    required Color accent,
    required Color primary,
    required Color secondary,
    required bool dark,
    required int maxLines,
  }) {
    final link = firstLinkInText(text);
    if (link == null) {
      return Text(
        text,
        maxLines: maxLines,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(
          fontSize: 12.5,
          height: 1.35,
          color: primary,
        ),
      );
    }
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          text,
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontSize: 12.5,
            height: 1.35,
            color: primary,
          ),
        ),
        LinkPreviewCard(
          url: link,
          color: primary,
          dark: dark,
        ),
      ],
    );
  }

  Widget _imagePreview(
    BuildContext context,
    dynamic mediaId, {
    required String label,
    required bool encrypted,
    required int conversationId,
    required Color accent,
    required Color secondary,
  }) {
    final headers = token == null || token!.isEmpty
        ? null
        : {'Authorization': 'Bearer $token'};
    return Row(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(8),
          child: SizedBox(
            width: 72,
            height: 72,
            child: mediaId is int
                ? (encrypted
                    ? E2eeImage(
                        mediaId: mediaId,
                        headers: headers,
                        conversationId: conversationId,
                        width: 72,
                        height: 72,
                      )
                    : AppNetworkImage(
                        url: AppConfig.absoluteUrl('/api/v1/media/$mediaId'),
                        headers: headers,
                        fit: BoxFit.cover,
                        lowQuality: true,
                        thumbnailWidth: 200,
                        persist: true,
                        errorWidget: Center(
                          child: Icon(
                            FluentIcons.photo,
                            size: 22,
                            color: secondary,
                          ),
                        ),
                      ))
                : Container(
                    color: accent.withValues(alpha: 0.10),
                    child: Icon(FluentIcons.photo, size: 22, color: accent),
                  ),
          ),
        ),
        const SizedBox(width: 8),
        Text(
          label,
          style: TextStyle(fontSize: 11, color: secondary),
        ),
      ],
    );
  }

  Widget _audioPreview(
    BuildContext context, {
    required dynamic mediaId,
    required String rawBody,
    required int conversationId,
    required Color accent,
    required Color secondary,
  }) {
    final encrypted = E2eeService.isEncryptedMedia(rawBody);
    final waveform = decodeVoiceWaveform(
      encrypted ? E2eeService.mediaName(rawBody) : rawBody,
    );
    if (mediaId is int) {
      return VoiceNoteBubble(
        mediaId: mediaId,
        token: token,
        color: accent,
        waveform: waveform,
        e2eeConversationId: encrypted ? conversationId : null,
      );
    }
    return Row(
      children: [
        Container(
          width: 28,
          height: 28,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            shape: BoxShape.circle,
          ),
          child: Icon(FluentIcons.microphone, size: 14, color: accent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            UiText.t(context, 'Pesan suara'),
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: secondary,
            ),
          ),
        ),
      ],
    );
  }

  Widget _pollPreview(
    BuildContext context,
    Map poll,
    Color accent,
    Color primary,
    Color secondary, {
    bool voting = false,
    ValueChanged<int>? onVote,
  }) {
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final theme = FluentTheme.of(context);
    final question = '${poll['question'] ?? ''}'.trim();
    final options = (poll['options'] is List)
        ? (poll['options'] as List).map((e) => '$e').toList()
        : const <String>[];
    final counts = (poll['counts'] is List)
        ? (poll['counts'] as List)
        : const <dynamic>[];
    final myVotes = (poll['my_votes'] is List)
        ? (poll['my_votes'] as List)
            .whereType<num>()
            .map((e) => e.toInt())
            .toSet()
        : const <int>{};
    final total = (poll['total_votes'] as num?)?.toInt() ??
        counts.fold<int>(
          0,
          (sum, value) => sum + (value is num ? value.toInt() : 0),
        );
    final multiple = poll['multiple'] == true;
    final closesAt =
        DateTime.tryParse('${poll['closes_at'] ?? ''}')?.toLocal();
    final closed = poll['closed'] == true ||
        poll['expired'] == true ||
        (closesAt != null && !closesAt.isAfter(DateTime.now()));
    final canVote = onVote != null && !closed && !voting;
    final shown = options.take(3).toList();
    final hiddenCount = options.length - shown.length;

    Widget optionRow(int i) {
      final voted = myVotes.contains(i);
      final label = shown[i];
      final count = i < counts.length && counts[i] is num
          ? (counts[i] as num).toInt()
          : 0;
      final row = Row(
        children: [
          Icon(
            multiple
                ? (voted
                    ? FluentIcons.checkbox_fill
                    : FluentIcons.checkbox)
                : (voted
                    ? FluentIcons.radio_btn_on
                    : FluentIcons.radio_btn_off),
            size: 12,
            color: voted ? accent : secondary,
          ),
          const SizedBox(width: 5),
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: voted ? FontWeight.w600 : FontWeight.w400,
                color: primary,
              ),
            ),
          ),
          const SizedBox(width: 6),
          Text(
            '$count',
            style: TextStyle(fontSize: 10.5, color: secondary),
          ),
        ],
      );
      return Semantics(
        button: canVote,
        enabled: canVote,
        selected: voted,
        label: '$label, $count',
        child: ExcludeSemantics(
          child: HoverButton(
            onPressed: canVote ? () => onVote(i) : null,
            builder: (context, states) {
              final hovered =
                  states.isHovered || states.isFocused || states.isPressed;
              return AnimatedContainer(
                duration: const Duration(milliseconds: 110),
                padding: const EdgeInsets.fromLTRB(5, 4, 6, 4),
                margin: const EdgeInsets.only(bottom: 2),
                decoration: BoxDecoration(
                  color: voted
                      ? accent.withValues(alpha: dark ? 0.20 : 0.11)
                      : (hovered
                          ? theme.resources.subtleFillColorSecondary
                              .withValues(alpha: dark ? 0.5 : 0.6)
                          : Colors.transparent),
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(
                    color: voted
                        ? accent.withValues(alpha: dark ? 0.42 : 0.34)
                        : Colors.transparent,
                    width: 0.6,
                  ),
                ),
                child: row,
              );
            },
          ),
        ),
      );
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(FluentIcons.poll_results, size: 14, color: accent),
            const SizedBox(width: 6),
            Expanded(
              child: Text(
                question.isEmpty ? UiText.t(context, 'Poll') : question,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  height: 1.25,
                  color: primary,
                ),
              ),
            ),
          ],
        ),
        if (shown.isNotEmpty) const SizedBox(height: 4),
        for (var i = 0; i < shown.length; i++) optionRow(i),
        if (hiddenCount > 0)
          Padding(
            padding: const EdgeInsets.only(left: 17, top: 1, bottom: 2),
            child: Text(
              '+$hiddenCount',
              style: TextStyle(fontSize: 10.5, color: secondary),
            ),
          ),
        const SizedBox(height: 2),
        Text(
          '$total ${UiText.t(context, 'suara')}',
          style: TextStyle(fontSize: 10.5, color: secondary),
        ),
      ],
    );
  }

  Widget _iconTextPreview(
    BuildContext context, {
    required IconData icon,
    required String title,
    String? subtitle,
    required Color accent,
    required Color secondary,
  }) {
    final primary = FluentTheme.of(context).resources.textFillColorPrimary;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(icon, size: 15, color: accent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                  color: primary,
                ),
              ),
              if (subtitle != null && subtitle.trim().isNotEmpty)
                Text(
                  subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: secondary),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _PinnedLocationCard extends StatelessWidget {
  const _PinnedLocationCard({
    required this.title,
    this.subtitle,
    required this.accent,
    required this.secondary,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final Color accent;
  final Color secondary;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final primary = theme.resources.textFillColorPrimary;
    final content = Row(
      children: [
        Container(
          width: 30,
          height: 30,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: 0.12),
            borderRadius: BorderRadius.circular(8),
          ),
          child: Icon(FluentIcons.location, size: 15, color: accent),
        ),
        const SizedBox(width: 8),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w500,
                  height: 1.3,
                  color: primary,
                ),
              ),
              if (subtitle != null && subtitle!.trim().isNotEmpty)
                Text(
                  subtitle!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 10.5, color: secondary),
                ),
            ],
          ),
        ),
        if (onTap != null) ...[
          const SizedBox(width: 4),
          Icon(FluentIcons.chevron_right, size: 12, color: secondary),
        ],
      ],
    );
    if (onTap == null) return content;
    return Semantics(
      button: true,
      label: title,
      child: ExcludeSemantics(
        child: HoverButton(
          onPressed: onTap,
          builder: (context, states) {
            final hovered = states.isHovered || states.isFocused;
            final pressed = states.isPressed;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 110),
              padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 2),
              decoration: BoxDecoration(
                color: pressed
                    ? accent.withValues(alpha: 0.12)
                    : (hovered ? theme.resources.subtleFillColorSecondary : Colors.transparent),
                borderRadius: BorderRadius.circular(8),
              ),
              child: content,
            );
          },
        ),
      ),
    );
  }
}

class _PinnedContactCard extends StatefulWidget {
  const _PinnedContactCard({
    super.key,
    required this.name,
    required this.handle,
    required this.account,
    required this.isContact,
    required this.token,
    required this.accent,
    required this.primary,
    required this.secondary,
    required this.dark,
    this.onLookup,
    this.onAdd,
  });

  final String name;
  final String handle;
  final Map<String, dynamic>? account;
  final bool isContact;
  final String? token;
  final Color accent;
  final Color primary;
  final Color secondary;
  final bool dark;
  final Future<Map<String, dynamic>?> Function(String handle)? onLookup;
  final Future<bool> Function(String handle, Map<String, dynamic> account)?
      onAdd;

  @override
  State<_PinnedContactCard> createState() => _PinnedContactCardState();
}

class _PinnedContactCardState extends State<_PinnedContactCard> {
  Map<String, dynamic>? _account;
  late bool _isContact;
  bool _loading = false;
  bool _adding = false;
  bool _lookupStarted = false;

  @override
  void initState() {
    super.initState();
    _account = widget.account;
    _isContact = widget.isContact;
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_account == null && !_lookupStarted && widget.onLookup != null) {
      _lookupStarted = true;
      _loading = true;
      _lookup();
    }
  }

  Future<void> _lookup() async {
    try {
      final account = await widget.onLookup!(widget.handle);
      if (!mounted) return;
      setState(() {
        _account = account;
        _loading = false;
      });
    } catch (_) {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _add() async {
    final account = _account;
    final add = widget.onAdd;
    if (account == null || add == null || _adding) return;
    setState(() => _adding = true);
    final ok = await add(widget.handle, account);
    if (!mounted) return;
    setState(() {
      _adding = false;
      if (ok) _isContact = true;
    });
  }

  String _initials() {
    final parts = widget.name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2)
        .toList();
    final buffer = StringBuffer();
    for (final part in parts) {
      final runes = part.runes;
      if (runes.isNotEmpty) {
        buffer.write(String.fromCharCode(runes.first).toUpperCase());
      }
    }
    return buffer.toString();
  }

  @override
  Widget build(BuildContext context) {
    final accent = widget.accent;
    final primary = widget.primary;
    final secondary = widget.secondary;
    final dark = widget.dark;
    final account = _account;
    final initials = _initials();
    final showAdd =
        !_isContact && account != null && widget.onAdd != null;
    return Semantics(
      label: '${UiText.t(context, 'Kontak')}: ${widget.name} @${widget.handle}',
      child: Container(
        padding: const EdgeInsets.fromLTRB(8, 6, 8, 6),
        decoration: BoxDecoration(
          color: accent.withValues(alpha: dark ? 0.15 : 0.09),
          borderRadius: BorderRadius.circular(9),
          border: Border.all(
            color: accent.withValues(alpha: dark ? 0.24 : 0.18),
            width: 0.6,
          ),
        ),
        child: Row(
          children: [
            if (account != null)
              AccountTypeAvatar(
                account: account,
                radius: 16,
                token: widget.token,
                showBadge: false,
                showStatusDot: true,
              )
            else if (_loading)
              SizedBox(
                width: 32,
                height: 32,
                child: Center(
                  child: ProgressRing(
                    strokeWidth: 1.5,
                    activeColor: accent,
                  ),
                ),
              )
            else
              Container(
                width: 32,
                height: 32,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: accent.withValues(alpha: dark ? 0.22 : 0.14),
                  shape: BoxShape.circle,
                ),
                child: initials.isEmpty
                    ? Icon(FluentIcons.contact, size: 16, color: accent)
                    : Text(
                        initials,
                        style: TextStyle(
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: accent,
                        ),
                      ),
              ),
            const SizedBox(width: 7),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    widget.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      height: 1.2,
                      color: primary,
                    ),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    '@${widget.handle}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 10.5,
                      height: 1.2,
                      color: secondary,
                    ),
                  ),
                ],
              ),
            ),
            if (showAdd) ...[
              const SizedBox(width: 6),
              SizedBox(
                height: 28,
                child: FilledButton(
                  style: ButtonStyle(
                    padding: const WidgetStatePropertyAll(
                      EdgeInsets.symmetric(horizontal: 8),
                    ),
                    shape: WidgetStatePropertyAll(
                      RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(7),
                      ),
                    ),
                  ),
                  onPressed: _adding ? null : _add,
                  child: _adding
                      ? SizedBox(
                          width: 12,
                          height: 12,
                          child: ProgressRing(
                            strokeWidth: 1.6,
                            activeColor: FluentTheme.of(context)
                                .accentColor
                                .basedOnLuminance(),
                          ),
                        )
                      : Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(FluentIcons.add, size: 12),
                            const SizedBox(width: 3),
                            Text(
                              UiText.t(context, 'Tambah'),
                              style: const TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
