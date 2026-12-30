import 'dart:async';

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
import '../widgets/app_dialog.dart';
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter/material.dart' show Icons;
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';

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
      final media = await auth.api.uploadBytes(
        'media',
        bytes: await picked.readAsBytes(),
        filename: picked.name,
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
    final title = await showAppDialog(context: context, builder: (context) => AppAlertDialog(
        title: Text(UiText.t(context, 'Ganti nama grup')),
        content: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [Text(UiText.t(context, 'Nama grup'), style: const TextStyle(fontSize: 12)), const SizedBox(height: 4), TextBox(controller: controller, autofocus: true)]),
        actionsPadding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
        actions: [
          Button(
            style: _buttonStyle(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 14),
            ),
            onPressed: () => Navigator.of(context).pop(),
            child: Text(UiText.t(context, 'Batal')),
          ),
          FilledButton(
            style: _buttonStyle(
              minimumSize: const Size(0, 44),
              padding: const EdgeInsets.symmetric(horizontal: 18),
            ),
            onPressed: () => Navigator.of(context).pop(controller.text.trim()),
            child: Text(UiText.t(context, 'Simpan')),
          ),
        ],
      ));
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
    final handle = await showAppSheet(context: context, isScrollControlled: true, builder: (_) => AddMemberSheet(excludeHandles: memberHandles));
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
    final confirmed = await showAppDialog(context: context, builder: (context) => AppAlertDialog(
        title: Text(UiText.t(context, 'Keluar dari grup?')),
        content: Text(
          UiText.t(context, 'Anda tidak akan menerima pesan grup ini lagi.'),
        ),
        actions: [
          Button(
            onPressed: () => Navigator.of(context).pop(false),
            child: Text(UiText.t(context, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(context).pop(true),
            child: Text(UiText.t(context, 'Keluar')),
          ),
        ],
      ));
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
    return AppScaffold(appBar: AppBar(leading: Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Text(UiText.t(context, 'Info grup'))), body: _loading
          ? const Center(child: ProgressRing())
          : ListView(
              padding: const EdgeInsets.all(16),
              children: [
                Card(child: Padding(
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
                                  color: _schemeOf(context).primary,
                                  shape: BoxShape.circle,
                                  border:
                                      Border.all(color: Colors.white, width: 2),
                                ),
                                child: _avatarBusy
                                    ? const SizedBox(
                                        width: 11,
                                        height: 11,
                                        child: ProgressRing(strokeWidth: 2),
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
                                      child: _iconBtn(padding: EdgeInsets.zero, constraints: const BoxConstraints(), visualDensity: VisualDensity.compact, tooltip:
                                            UiText.t(context, 'Ganti nama'), onPressed: _busy ? null : _rename, icon: const Icon(
                                          Icons.edit_outlined,
                                          size: 17,
                                        )),
                                    ),
                                ],
                              ),
                              Text(
                                UiText.t(
                                  context,
                                  '{0} anggota',
                                  ['${_members.length}'],
                                ),
                                style: FluentTheme.of(context).typography.caption
                                    ?.copyWith(height: 1.2),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )),
                const SizedBox(height: 12),
                AnimatedContainer(
                  key: _shareKey,
                  duration: const Duration(milliseconds: 300),
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(12),
                    color: _shareHighlighted
                        ? context.sekitar.warningContainer.withValues(alpha: 0.3)
                        : Colors.transparent,
                  ),
                  child: Card(child: ListTile(contentPadding: const EdgeInsets.fromLTRB(10, 0, 6, 0), leading: Icon(
                      _sharingLocation && realtimeOn
                          ? Icons.location_on
                          : Icons.location_off_outlined,
                      size: 20,
                      color: _sharingLocation && realtimeOn
                          ? _schemeOf(context).primary
                          : null,
                    ), title: Text(
                      UiText.t(context, 'Bagikan lokasi ke grup ini'),
                      style: const TextStyle(fontSize: 13),
                    ), subtitle: Text(
                      UiText.t(
                        context,
                        'Hanya untuk grup ini. Grup lain tetap bisa '
                        'Anda tolak.',
                      ),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 10.5, height: 1.25),
                    ), trailing: ToggleSwitch(checked: _sharingLocation && realtimeOn, onChanged: (!realtimeOn || _locationBusy)
                        ? null
                        : _toggleLocation))),
                ),
                if (!realtimeOn)
                  Container(
                    margin: const EdgeInsets.only(top: 8),
                    padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
                    decoration: BoxDecoration(
                      color: warningTone(context).bg,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: warningTone(context).border),
                    ),
                    child: Row(
                      children: [
                        Icon(Icons.warning_amber_rounded,
                            size: 18, color: warningTone(context).icon),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            l10n.groupLocationNeedsRealtime,
                            maxLines: 3,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              fontSize: 11.5,
                              height: 1.3,
                              color: warningTone(context).title,
                            ),
                          ),
                        ),
                        const SizedBox(width: 4),
                        Button(
                          onPressed: () => Navigator.of(context).push(
                            FluentPageRoute<void>(
                              builder: (_) => AppScaffold(
                                appBar: AppBar(leading: Tooltip(
          message: MaterialLocalizations.of(context).backButtonTooltip,
          child: IconButton(
            icon: const Icon(Icons.arrow_back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Text(l10n.settingsTitle)),
                                body: const SettingsScreen(
                                  highlightRealtimeLocation: true,
                                ),
                              ),
                            ),
                          ),
                          style: _buttonStyle(
                            foregroundColor: warningTone(context).icon,
                            visualDensity: VisualDensity.compact,
                            padding:
                                const EdgeInsets.symmetric(horizontal: 8),
                            minimumSize: const Size(0, 44),
                          ),
                          child: Text(
                            l10n.openSettings,
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                      ],
                    ),
                  ),
                const SizedBox(height: 6),
                if (_isOwner)
                  Padding(
                    padding: const EdgeInsets.only(right: 10),
                    child: Align(
                      alignment: AlignmentDirectional.centerEnd,
                      child: Button(style: _buttonStyle(
                        minimumSize: const Size(0, 44),
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        visualDensity: VisualDensity.compact,
                      ), onPressed: _busy ? null : _addMember, child: _btnChild(const Icon(Icons.person_add_alt_1, size: 18), Text(UiText.t(context, 'Tambah anggota')))),
                    ),
                  ),
                for (var i = 0; i < _members.length; i++) ...[
                  if (i > 0) const Divider(size: 1, style: DividerThemeData(thickness: 0.5)),
                  Builder(builder: (context) {
                    final member = _members[i];
                    return GestureDetector(onTap: null, child: Padding(
                        padding:
                            const EdgeInsets.fromLTRB(10, 6, 4, 6),
                        child: Row(
                          children: [
                            AccountTypeAvatar(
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
                            const SizedBox(width: 10),
                            Expanded(
                              child: Column(
                                crossAxisAlignment:
                                    CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${member['display_name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 14,
                                      height: 1.15,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                  Text(
                                    '@${member['handle'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 11.5,
                                      height: 1.15,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (_isOwner &&
                                member['user_id'] != myId &&
                                member['role'] != 'owner')
                              _iconBtn(visualDensity: VisualDensity.compact, padding: EdgeInsets.zero, constraints: const BoxConstraints(
                                    minWidth: 34, minHeight: 34), onPressed: _busy
                                    ? null
                                    : () => _removeMember(member), icon: const Icon(
                                    Icons.person_remove_outlined,
                                    size: 20), tooltip: UiText.t(context, 'Keluarkan')),
                          ],
                        ),
                      ));
                  }),
                ],
                const SizedBox(height: 18),
                OutlinedButton(style: _buttonStyle(
                    minimumSize: const Size.fromHeight(44),
                  ), onPressed: _busy ? null : _leave, child: _btnChild(Icon(Icons.logout,
                      color: _schemeOf(context).error), Text(
                    UiText.t(context, 'Keluar dari grup'),
                    style:
                        TextStyle(color: _schemeOf(context).error),
                  ))),
              ],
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


ButtonStyle _buttonStyle({
  Color? foregroundColor, Size? minimumSize, EdgeInsetsGeometry? padding, VisualDensity? visualDensity,
}) {
  return ButtonStyle(
    foregroundColor: WidgetStatePropertyAll(foregroundColor),
    padding: padding != null ? WidgetStatePropertyAll(padding) : null,
  );
}

Widget _btnChild(Widget? icon, Widget? label) {
  return Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      if (icon != null) icon,
      if (icon != null && label != null) const SizedBox(width: 6),
      if (label != null) Flexible(child: label),
    ],
  );
}

Widget _iconBtn({
  BoxConstraints? constraints, required Widget icon, VoidCallback? onPressed, EdgeInsetsGeometry? padding, String? tooltip, VisualDensity? visualDensity,
}) {
  Widget themed = icon;
  final button = IconButton(
    icon: themed,
    onPressed: onPressed,
  );
  return tooltip != null && tooltip.isNotEmpty
      ? Tooltip(message: tooltip, child: button)
      : button;
}
