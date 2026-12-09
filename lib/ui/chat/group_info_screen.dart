import 'dart:async';

import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:provider/provider.dart';

import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../settings/settings_screen.dart';
import '../widgets/account_type_avatar.dart';
import '../widgets/group_avatar.dart';
import 'add_member_sheet.dart';

class GroupInfoScreen extends StatefulWidget {
  const GroupInfoScreen({
    super.key,
    required this.conversationId,
    this.initial,
    this.highlightLocationShare = false,
  });

  final int conversationId;
  final Map<String, dynamic>? initial;

  /// Scrolls to and briefly highlights the group location switch.
  final bool highlightLocationShare;

  @override
  State<GroupInfoScreen> createState() => _GroupInfoScreenState();
}

class _GroupInfoScreenState extends State<GroupInfoScreen> {
  Map<String, dynamic>? _conversation;
  bool _loading = true;
  bool _busy = false;
  bool _avatarBusy = false;
  bool _sharingLocation = false;
  bool _locationBusy = false;
  bool _shareHighlighted = false;
  bool _shareHighlightScheduled = false;
  final GlobalKey _shareKey = GlobalKey();
  Timer? _shareHighlightTimer;

  @override
  void initState() {
    super.initState();
    _conversation = widget.initial;
    _load();
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/${widget.conversationId}',
          );
      if (!mounted) return;
      final conversation = data is Map ? data['conversation'] : null;
      if (conversation is Map) {
        setState(() {
          _conversation = Map<String, dynamic>.from(conversation);
        });
      }
      await _loadLiveLocation();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
      if (widget.highlightLocationShare && !_shareHighlightScheduled) {
        _shareHighlightScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          Future<void>.delayed(const Duration(milliseconds: 300), () {
            if (mounted) _highlightShare();
          });
        });
      }
    }
  }

  void _highlightShare() {
    final target = _shareKey.currentContext;
    if (target != null) {
      Scrollable.ensureVisible(
        target,
        duration: const Duration(milliseconds: 450),
        curve: Curves.easeInOut,
        alignment: 0.3,
      );
    }
    setState(() => _shareHighlighted = true);
    _shareHighlightTimer?.cancel();
    _shareHighlightTimer = Timer(const Duration(seconds: 3), () {
      if (mounted) setState(() => _shareHighlighted = false);
    });
  }

  Future<void> _loadLiveLocation() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/${widget.conversationId}/live-location',
          );
      if (!mounted) return;
      final items = data is Map && data['data'] is List
          ? (data['data'] as List).whereType<Map>()
          : const <Map>[];
      final myId = context.read<AuthStore>().user?['user_id'];
      setState(() {
        _sharingLocation = items.any((item) => item['user_id'] == myId);
      });
    } catch (_) {
      // Location sharing state is best-effort.
    }
  }

  Future<void> _toggleLocation(bool value) async {
    if (_locationBusy) return;
    final noGps = UiText.t(context, 'Lokasi GPS tidak tersedia.');
    setState(() => _locationBusy = true);
    final auth = context.read<AuthStore>();
    try {
      if (value) {
        await auth.api.put('me/consents/location', {
          'granted': true,
          'policy_version': '1.0',
        });
        final position = await LocationService.current();
        if (position == null) {
          throw Exception(noGps);
        }
        await auth.api.put(
          'conversations/${widget.conversationId}/live-location',
          {
            'lat': position.latitude,
            'lng': position.longitude,
            'expires_in': 3600,
          },
        );
      } else {
        await auth.api.delete(
          'conversations/${widget.conversationId}/live-location',
        );
      }
      await auth.refresh();
      await _loadLiveLocation();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _locationBusy = false);
    }
  }

  List<Map<String, dynamic>> get _members {
    final raw = _conversation?['members'];
    if (raw is! List) return [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  bool get _isOwner {
    final auth = context.read<AuthStore>();
    final myId = auth.user?['user_id'];
    return _members.any(
        (member) => member['user_id'] == myId && member['role'] == 'owner');
  }

  Future<void> _pickAvatar() async {
    if (_avatarBusy) return;
    final picked = await ImagePicker().pickImage(
      source: ImageSource.gallery,
      imageQuality: 85,
      maxWidth: 1200,
    );
    if (picked == null || !mounted) return;
    setState(() => _avatarBusy = true);
    final auth = context.read<AuthStore>();
    final uploadFailed = UiText.t(context, 'Upload foto grup gagal.');
    try {
      final media = await auth.api.uploadFile(
        'media',
        filePath: picked.path,
        purpose: 'avatar',
      );
      final payload = media['media'];
      if (payload is! Map || payload['media_id'] is! int) {
        throw Exception(uploadFailed);
      }
      await auth.api.patch(
        'conversations/${widget.conversationId}',
        {'avatar_media_id': payload['media_id']},
      );
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _avatarBusy = false);
    }
  }

  Future<void> _rename() async {
    final controller =
        TextEditingController(text: '${_conversation?['title'] ?? ''}');
    final title = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(UiText.t(context, 'Ganti nama grup')),
        content: TextField(
          controller: controller,
          autofocus: true,
          decoration: InputDecoration(
            labelText: UiText.t(context, 'Nama grup'),
          ),
        ),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
        actions: [
          TextButton(
            style: TextButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Batal')),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              minimumSize: const Size(0, 40),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(UiText.t(context, 'Simpan')),
          ),
        ],
      ),
    );
    if (title == null || title.isEmpty || !mounted) return;
    await _run(() => context.read<AuthStore>().api.patch(
          'conversations/${widget.conversationId}',
          {'title': title},
        ));
  }

  Future<void> _addMember() async {
    final memberHandles = _members
        .map((member) => '${member['handle'] ?? ''}'.toLowerCase())
        .where((handle) => handle.isNotEmpty)
        .toSet();
    final handle = await showModalBottomSheet<String>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AddMemberSheet(excludeHandles: memberHandles),
    );
    if (handle == null || handle.isEmpty || !mounted) return;
    await _run(() => context.read<AuthStore>().api.post(
          'conversations/${widget.conversationId}/members',
          {'username': handle},
        ));
  }

  Future<void> _removeMember(Map<String, dynamic> member) async {
    await _run(() => context.read<AuthStore>().api.delete(
          'conversations/${widget.conversationId}/members/${member['user_id']}',
        ));
  }

  Future<void> _leave() async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(UiText.t(context, 'Keluar dari grup?')),
        content: Text(
          UiText.t(context, 'Anda tidak akan menerima pesan grup ini lagi.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(UiText.t(context, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(UiText.t(context, 'Keluar')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    try {
      await context
          .read<AuthStore>()
          .api
          .delete('conversations/${widget.conversationId}');
      if (!mounted) return;
      Navigator.of(context).pop('left');
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _run(Future<dynamic> Function() action) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await action();
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final title =
        '${_conversation?['title'] ?? UiText.t(context, 'Info grup')}';
    final auth = context.watch<AuthStore>();
    final myId = auth.user?['user_id'];
    final realtimeOn = auth.backgroundLocation && auth.locationConsent;
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Text(UiText.t(context, 'Info grup')),
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(14, 12, 6, 12),
                    child: Row(
                      children: [
                        GestureDetector(
                          onTap: _pickAvatar,
                          child: Stack(
                            alignment: Alignment.bottomRight,
                            children: [
                              GroupAvatar(
                                mediaId:
                                    _conversation?['avatar_media_id'] as int?,
                                token:
                                    context.read<AuthStore>().api.accessToken,
                                radius: 30,
                              ),
                              Container(
                                padding: const EdgeInsets.all(4),
                                decoration: BoxDecoration(
                                  color: Theme.of(context).colorScheme.primary,
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: Colors.white, width: 2),
                                ),
                                child: _avatarBusy
                                    ? const SizedBox(
                                        width: 11,
                                        height: 11,
                                        child: CircularProgressIndicator(
                                            strokeWidth: 2),
                                      )
                                    : const Icon(Icons.photo_camera,
                                        size: 13, color: Colors.white),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 18,
                                        fontWeight: FontWeight.w700,
                                        height: 1.15,
                                      ),
                                    ),
                                  ),
                                  if (_isOwner)
                                    SizedBox(
                                      width: 26,
                                      height: 26,
                                      child: IconButton(
                                        padding: EdgeInsets.zero,
                                        constraints: const BoxConstraints(),
                                        visualDensity: VisualDensity.compact,
                                        tooltip:
                                            UiText.t(context, 'Ganti nama'),
                                        onPressed: _busy ? null : _rename,
                                        icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 17,
                                        ),
                                      ),
                                    ),
                                ],
                              ),
                              Text(
                                UiText.t(
                                  context,
                                  '{0} anggota',
                                  ['${_members.length}'],
                                ),
                                style: Theme.of(context)
                                    .textTheme
                                    .bodySmall
                                    ?.copyWith(height: 1.2),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                AnimatedContainer(
                  key: _shareKey,
                  duration: const Duration(milliseconds: 300),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: _shareHighlighted
                        ? const Color(0xFFFFE082).withValues(alpha: 0.3)
                        : Colors.transparent,
                  ),
                  child: Card(
                    child: SwitchListTile(
                    dense: true,
                    contentPadding: const EdgeInsets.fromLTRB(10, 0, 6, 0),
                    value: _sharingLocation && realtimeOn,
                    onChanged: (!realtimeOn || _locationBusy)
                        ? null
                        : _toggleLocation,
                    secondary: Icon(
                      _sharingLocation && realtimeOn
                          ? Icons.location_on
                          : Icons.location_off_outlined,
                      size: 20,
                      color: _sharingLocation && realtimeOn
                          ? Theme.of(context).colorScheme.primary
                          : null,
                    ),
                    title: Text(
                      UiText.t(context, 'Bagikan lokasi ke grup ini'),
                      style: const TextStyle(fontSize: 13),
                    ),
                    subtitle: Text(
                      UiText.t(
                        context,
                        'Hanya untuk grup ini. Grup lain tetap bisa '
                        'Anda tolak.',
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, height: 1.25),
                    ),
                    ),
                  ),
                ),
                if (!realtimeOn)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                    decoration: BoxDecoration(
                      color: const Color(0xFFFFF3CD),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: const Color(0xFFF0C36D)),
                    ),
                    child: Row(
                      children: [
                        const Icon(Icons.warning_amber_rounded,
                            size: 18, color: Color(0xFF8A5A00)),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.groupLocationNeedsRealtime,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: Color(0xFF5C4200),
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        TextButton(
                          onPressed: () => Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => Scaffold(
                                appBar: AppBar(
                                  title: Text(l10n.settingsTitle),
                                ),
                                body: const SettingsScreen(
                                  highlightRealtimeLocation: true,
                                ),
                              ),
                            ),
                          ),
                          style: TextButton.styleFrom(
                            foregroundColor: const Color(0xFF8A5A00),
                            visualDensity: VisualDensity.compact,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 34),
                          ),
                          child: Text(
                            l10n.openSettings,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 12),
                Row(
                  children: [
                    Text(UiText.t(context, 'Anggota'),
                        style: Theme.of(context)
                            .textTheme
                            .titleMedium
                            ?.copyWith(fontWeight: FontWeight.w700)),
                    const Spacer(),
                    if (_isOwner)
                      TextButton.icon(
                        onPressed: _busy ? null : _addMember,
                        icon: const Icon(Icons.person_add_alt_1, size: 18),
                        label: Text(UiText.t(context, 'Tambah')),
                      ),
                  ],
                ),
                const SizedBox(height: 6),
                Card(
                  child: Column(
                    children: [
                      for (final member in _members)
                        ListTile(
                          dense: true,
                          visualDensity: VisualDensity.compact,
                          contentPadding:
                              const EdgeInsets.only(left: 12, right: 4),
                          leading: AccountTypeAvatar(
                            account: {
                              'account_id': member['account_id'],
                              'type_code': 'personal',
                              'display_name': member['display_name'],
                              'handle': member['handle'],
                              'avatar_media_id': member['avatar_media_id'],
                              'is_online': member['is_online'] == true,
                            },
                            radius: 18,
                            token:
                                context.read<AuthStore>().api.accessToken,
                            showBadge: false,
                            showStatusDot: true,
                          ),
                          title: Text(
                            '${member['display_name'] ?? ''}',
                            style: const TextStyle(fontSize: 14),
                          ),
                          subtitle: Row(
                            children: [
                              Flexible(
                                child: Text(
                                  '@${member['handle'] ?? ''}',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontSize: 11.5),
                                ),
                              ),
                              const SizedBox(width: 6),
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: (member['is_online'] == true
                                          ? const Color(0xFF16A34A)
                                          : const Color(0xFF94A3B8))
                                      .withValues(alpha: 0.14),
                                  borderRadius: BorderRadius.circular(20),
                                ),
                                child: Text(
                                  UiText.t(
                                    context,
                                    member['is_online'] == true
                                        ? 'Online'
                                        : 'Offline',
                                  ),
                                  style: TextStyle(
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.w600,
                                    color: member['is_online'] == true
                                        ? const Color(0xFF15803D)
                                        : const Color(0xFF64748B),
                                  ),
                                ),
                              ),
                            ],
                          ),
                          trailing: _isOwner &&
                                  member['user_id'] != myId &&
                                  member['role'] != 'owner'
                              ? IconButton(
                                  visualDensity: VisualDensity.compact,
                                  padding: EdgeInsets.zero,
                                  constraints: const BoxConstraints(
                                      minWidth: 34, minHeight: 34),
                                  onPressed: _busy
                                      ? null
                                      : () => _removeMember(member),
                                  icon: const Icon(
                                      Icons.person_remove_outlined,
                                      size: 20),
                                  tooltip: UiText.t(context, 'Keluarkan'),
                                )
                              : null,
                        ),
                    ],
                  ),
                ),
                const SizedBox(height: 18),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    minimumSize: const Size.fromHeight(44),
                  ),
                  onPressed: _busy ? null : _leave,
                  icon: Icon(Icons.logout,
                      color: Theme.of(context).colorScheme.error),
                  label: Text(
                    UiText.t(context, 'Keluar dari grup'),
                    style:
                        TextStyle(color: Theme.of(context).colorScheme.error),
                  ),
                ),
              ],
            ),
    );
  }
}
