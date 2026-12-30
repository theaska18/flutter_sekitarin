import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/foundation.dart'
    show kIsWeb, defaultTargetPlatform, TargetPlatform;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:provider/provider.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../config.dart';
import '../../l10n/ui_text.dart';
import '../../services/live_host_service.dart';
import '../../state/auth_store.dart';
import '../business/business_manage_screen.dart';
import '../common.dart';
import '../widgets/app_network_image.dart';
import 'live_guest_tiles.dart';
import 'live_host_preview.dart';
import 'live_widgets.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';

bool _nativeMediaPermission() =>
    !kIsWeb &&
    (defaultTargetPlatform == TargetPlatform.android ||
        defaultTargetPlatform == TargetPlatform.iOS);

class LiveHostScreen extends StatefulWidget {
  const LiveHostScreen({
    super.key,
    required this.account,
    this.initialLive,
    this.editLive,
    this.resumeSession = false,
  });

  final Map<String, dynamic> account;
  final Map<String, dynamic>? initialLive;
  final Map<String, dynamic>? editLive;
  final bool resumeSession;

  @override
  State<LiveHostScreen> createState() => _LiveHostScreenState();
}

class _LiveHostScreenState extends State<LiveHostScreen> {
  final _title = TextEditingController();
  final _description = TextEditingController();
  final _comment = TextEditingController();
  final _productSearch = TextEditingController();
  final Set<int> _selected = <int>{};
  List<Map<String, dynamic>> _services = [];
  bool _loadingServices = true;
  bool _starting = false;
  Map<String, dynamic>? _editingLive;
  int? _coverMediaId;
  bool _commentsEnabled = true;
  String _visibility = 'public';
  bool _cameraGranted = false;
  bool _micGranted = false;
  bool _networkOnline = true;
  bool _titleTouched = false;
  bool _showValidation = false;
  String _productQuery = '';
  Timer? _draftTimer;

  final LiveHostService _s = LiveHostService.instance;
  final LiveLikeOverlayController _heartController =
      LiveLikeOverlayController();
  final Set<int> _guestActionBusy = <int>{};
  int _seenLikeCount = 0;
  DateTime? _scheduledAt;
  bool _endingLive = false;

  Map<String, dynamic>? get _live => _s.live;
  bool get _muted => _s.muted;
  bool get _streamConnected => _s.streamConnected;
  String? get _streamError =>
      _s.streamErrorKey == null ? null : UiText.t(context, _s.streamErrorKey!);
  List<Map<String, dynamic>> get _comments => _s.comments;
  List<int> get _joinedCounts => _s.joinedCounts;
  List<Map<String, dynamic>> get _products => _s.products;
  Map<String, dynamic>? get _pinned => _s.pinned;
  int get _viewerCount => _s.viewerCount;
  int get _peakViewerCount => _s.peakViewerCount;
  int get _likeCount => _s.likeCount;
  int get _orderCount => _s.orderCount;
  num get _gmv => _s.gmv;
  String get _currency => _s.currency;
  List<Map<String, dynamic>> get _recentOrders => _s.recentOrders;

  int get _accountId => widget.account['account_id'] as int;
  bool get _isPersonal => '${widget.account['type_code']}' == 'personal';

  @override
  void initState() {
    super.initState();
    _seenLikeCount = _s.likeCount;
    _s.addListener(_onHostLiveChanged);
    if (widget.resumeSession && _s.isActive) {
      return;
    }
    if (widget.initialLive != null) {
      final live = Map<String, dynamic>.from(widget.initialLive!);
      unawaited(_s.startSession(
        api: Provider.of<AuthStore>(context, listen: false).api,
        accountData: widget.account,
        liveData: live,
      ));
      return;
    }
    if (widget.editLive != null) {
      final live = Map<String, dynamic>.from(widget.editLive!);
      _editingLive = live;
      _title.text = '${live['title'] ?? ''}';
      _description.text = '${live['description'] ?? ''}';
      if (live['scheduled_at'] != null) {
        _scheduledAt = DateTime.tryParse('${live['scheduled_at']}')?.toLocal();
      }
      if (live['cover_media_id'] is int) {
        _coverMediaId = live['cover_media_id'] as int;
      }
      _commentsEnabled = live['comments_enabled'] != false;
      _visibility = '${live['visibility'] ?? 'public'}';
    }
    _title.addListener(_onSetupChanged);
    _description.addListener(_onSetupChanged);
    _productSearch.addListener(() {
      if (mounted) setState(() => _productQuery = _productSearch.text);
    });
    if (_isPersonal) {
      _loadingServices = false;
    } else {
      _loadServices();
    }
    _refreshPreflight();
  }

  void _onSetupChanged() {
    if (!mounted || _isPersonal) return;
    if (widget.editLive == null && !_s.isActive) {
      setState(() {});
      _queueDraftSave();
    }
  }

  void _onHostLiveChanged() {
    if (!mounted) return;
    final count = _s.likeCount;
    if (count > _seenLikeCount) {
      final delta = (count - _seenLikeCount).clamp(1, 8);
      for (var i = 0; i < delta; i++) {
        _heartController.addHeart();
      }
    }
    _seenLikeCount = count;
  }

  List<Map<String, dynamic>> _joinRequests() {
    final raw = _live?['join_requests'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  List<Map<String, dynamic>> _joinedGuests() {
    final raw = _live?['guests'];
    if (raw is! List) return const [];
    return raw
        .whereType<Map>()
        .map((item) => Map<String, dynamic>.from(item))
        .where((item) => '${item['status'] ?? ''}' == 'live')
        .toList();
  }

  Widget _hostGuestsOverlay() {
    final requests = _joinRequests();
    if (requests.isEmpty) return const SizedBox.shrink();
    return _joinRequestsCard();
  }

  Widget _participantsPill() {
    final guests = _joinedGuests();
    if (guests.isEmpty) return const SizedBox.shrink();
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: _showParticipantsSheet,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          child: Center(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.42),
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: Colors.white.withValues(alpha: 0.16),
                ),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Icon(Icons.groups_rounded,
                      size: 15, color: Colors.white),
                  const SizedBox(width: 5),
                  Text(
                    '${UiText.t(context, 'Peserta')} · ${guests.length}',
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 11.5,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _showParticipantsSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: ListenableBuilder(
          listenable: _s,
          builder: (context, _) {
            final guests = _joinedGuests();
            return ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 560, maxHeight: 440),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 0, 12, 8),
                    child: Row(
                      children: [
                        const Icon(Icons.groups_rounded, size: 18),
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '${UiText.t(context, 'Peserta')} · ${guests.length}',
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1),
                  if (guests.isEmpty)
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 18, 16, 22),
                      child: Text(
                        UiText.t(context, 'Belum ada peserta yang bergabung.'),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 12.5,
                        ),
                      ),
                    )
                  else
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        padding: const EdgeInsets.symmetric(vertical: 4),
                        itemCount: guests.length,
                        separatorBuilder: (_, __) => const Divider(
                          height: 1,
                          indent: 58,
                        ),
                        itemBuilder: (context, index) {
                          final guest = guests[index];
                          final gid = guest['guest_id'] is int
                              ? guest['guest_id'] as int
                              : -1;
                          final busy = _guestActionBusy.contains(gid);
                          final name =
                              '${guest['display_name'] ?? ''}'.trim().isEmpty
                                  ? UiText.t(context, 'Pengguna')
                                  : '${guest['display_name']}';
                          final handle = '${guest['handle'] ?? ''}'.trim();
                          return ListTile(
                            dense: true,
                            contentPadding:
                                const EdgeInsets.fromLTRB(14, 0, 8, 0),
                            leading: LiveAvatar(host: guest, radius: 16),
                            title: Text(
                              name,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: handle.isEmpty
                                ? null
                                : Text(
                                    '@$handle',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(fontSize: 11.5),
                                  ),
                            trailing: IconButton(
                              tooltip: UiText.t(context, 'Keluarkan peserta'),
                              onPressed: busy
                                  ? null
                                  : () => _confirmRemoveGuest(guest),
                              icon: busy
                                  ? const SizedBox(
                                      width: 18,
                                      height: 18,
                                      child: CircularProgressIndicator(
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.person_remove_outlined,
                                      color: Color(0xFFFCA5A5),
                                    ),
                            ),
                          );
                        },
                      ),
                    ),
                ],
              ),
            );
          },
        ),
      ),
    );
  }

  Future<void> _confirmRemoveGuest(Map<String, dynamic> guest) async {
    final id = _live?['live_id'];
    final gid = guest['guest_id'];
    if (id is! int || gid is! int || _guestActionBusy.contains(gid)) return;
    final name = '${guest['display_name'] ?? ''}'.trim().isEmpty
        ? UiText.t(context, 'peserta')
        : '${guest['display_name']}';
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Keluarkan peserta?')),
        content: Text(
          UiText.t(dialogContext, '{0} akan dikeluarkan dari live.', [name]),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Keluarkan')),
          ),
        ],
      ),
    );
    if (confirmed != true || !mounted) return;
    setState(() => _guestActionBusy.add(gid));
    try {
      await context.read<AuthStore>().api.post(
            'live/$id/guest/$gid/leave',
            const {},
            '$_accountId',
          );
      await _s.refreshNow();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _guestActionBusy.remove(gid));
    }
  }

  Widget _broadcastStage(BuildContext context, Widget preview) {
    final guests = _joinedGuests();
    if (guests.isEmpty) return preview;
    return LiveMeetingLayout(
      room: _s.room,
      hostView: preview,
      hostName: '${widget.account['display_name'] ?? ''}',
      guests: guests,
      spacing: 3,
    );
  }

  bool get _allowJoin => _live?['allow_join'] == true;

  Future<void> _setAllowJoin(bool allow) async {
    final id = _live?['live_id'];
    if (id is! int) return;
    try {
      final data = await context.read<AuthStore>().api.post(
            'live/$id/join-settings',
            {'allow_join': allow},
            '$_accountId',
          );
      final fresh = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (fresh != null) _s.applyLivePayload(fresh);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _decideGuest(int guestId, bool approve) async {
    final id = _live?['live_id'];
    if (id is! int || _guestActionBusy.contains(guestId)) return;
    setState(() => _guestActionBusy.add(guestId));
    try {
      await context.read<AuthStore>().api.post(
            'live/$id/guest/$guestId/${approve ? 'approve' : 'reject'}',
            const {},
            '$_accountId',
          );
      await _s.refreshNow();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _guestActionBusy.remove(guestId));
    }
  }

  @override
  void dispose() {
    _s.removeListener(_onHostLiveChanged);
    _draftTimer?.cancel();
    _title.removeListener(_onSetupChanged);
    _description.removeListener(_onSetupChanged);
    _title.dispose();
    _description.dispose();
    _comment.dispose();
    _productSearch.dispose();
    super.dispose();
  }

  DateTime? _startedAtOf(Map<String, dynamic>? live) {
    final raw = '${live?['started_at'] ?? ''}';
    if (raw.isEmpty) return null;
    return DateTime.tryParse(raw)?.toLocal();
  }

  Future<Map<String, dynamic>?> _readDraft() async {
    if (widget.editLive != null) return null;
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('live_draft_$_accountId');
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw);
      return decoded is Map ? Map<String, dynamic>.from(decoded) : null;
    } catch (_) {
      return null;
    }
  }

  void _applyDraft(Map<String, dynamic> draft, List<int> validIds) {
    if (_title.text.trim().isEmpty && draft['title'] is String) {
      _title.text = '${draft['title']}';
    }
    if (_description.text.trim().isEmpty && draft['description'] is String) {
      _description.text = '${draft['description']}';
    }
    if (draft['scheduled_at'] is String) {
      _scheduledAt = DateTime.tryParse('${draft['scheduled_at']}')?.toLocal();
    }
    if (draft['cover_media_id'] is int) {
      _coverMediaId = draft['cover_media_id'] as int;
    }
    if (draft['comments_enabled'] is bool) {
      _commentsEnabled = draft['comments_enabled'] as bool;
    }
    if (draft['visibility'] is String) {
      _visibility = '${draft['visibility']}';
    }
    if (draft['service_ids'] is List) {
      _selected.clear();
      for (final raw in draft['service_ids'] as List) {
        final id = raw is int ? raw : int.tryParse('$raw');
        if (id != null && validIds.contains(id)) _selected.add(id);
      }
    }
  }

  Future<void> _loadServices() async {
    try {
      final data = await context.read<AuthStore>().api.get(
        'accounts/$_accountId/services',
        query: {'include_inactive': '1'},
      );
      final rows = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .where((item) =>
                  item['is_active'] != false && '${item['kind']}' != 'ride')
              .toList()
          : <Map<String, dynamic>>[];
      final validIds = rows.map((item) => item['service_id'] as int).toList();
      final draft = await _readDraft();
      final editing = _editingLive;
      if (!mounted) return;
      setState(() {
        _services = rows;
        _selected.clear();
        if (editing != null) {
          final products = editing['products'];
          if (products is List) {
            for (final item in products) {
              if (item is Map && item['service_id'] is int) {
                final id = item['service_id'] as int;
                if (validIds.contains(id)) _selected.add(id);
              }
            }
          }
        } else if (draft != null) {
          _applyDraft(draft, validIds);
        }
        _loadingServices = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _loadingServices = false);
      showErrorSnack(context, error);
    }
  }

  Future<void> _refreshPreflight() async {
    try {
      final nativeGate = _nativeMediaPermission();
      final cam = nativeGate
          ? await Permission.camera.status
          : PermissionStatus.granted;
      final mic = nativeGate
          ? await Permission.microphone.status
          : PermissionStatus.granted;
      List<ConnectivityResult> results;
      try {
        results = await Connectivity().checkConnectivity();
      } catch (_) {
        results = const [ConnectivityResult.wifi];
      }
      if (!mounted) return;
      setState(() {
        _cameraGranted = cam.isGranted;
        _micGranted = mic.isGranted;
        _networkOnline = results.any((item) => item != ConnectivityResult.none);
      });
    } catch (_) {}
  }

  Future<void> _requestPreflightPermissions() async {
    if (_nativeMediaPermission()) {
      await [Permission.camera, Permission.microphone].request();
    }
    await _refreshPreflight();
  }

  void _queueDraftSave() {
    if (widget.editLive != null || _s.isActive || _isPersonal) return;
    _draftTimer?.cancel();
    _draftTimer = Timer(const Duration(milliseconds: 700), () {
      _saveDraft(showSnack: false);
    });
  }

  Future<void> _saveDraft({bool showSnack = false}) async {
    if (widget.editLive != null || _s.isActive || _isPersonal) return;
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(
        'live_draft_$_accountId',
        jsonEncode({
          'title': _title.text,
          'description': _description.text,
          'service_ids': _selected.toList(),
          'scheduled_at': _scheduledAt?.toUtc().toIso8601String(),
          'cover_media_id': _coverMediaId,
          'comments_enabled': _commentsEnabled,
          'visibility': _visibility,
        }),
      );
      if (showSnack && mounted) {
        final message = UiText.t(context, 'Draf tersimpan.');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(message)),
        );
      }
    } catch (_) {}
  }

  Future<void> _clearDraft() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.remove('live_draft_$_accountId');
    } catch (_) {}
  }

  bool get _canSubmit {
    if (_starting) return false;
    if (_isPersonal) return true;
    return _title.text.trim().isNotEmpty &&
        _selected.isNotEmpty &&
        !_loadingServices;
  }

  Future<void> _startLive() async {
    setState(() => _showValidation = true);
    final title = _isPersonal && _title.text.trim().isEmpty
        ? UiText.t(context, 'Siaran langsung')
        : _title.text.trim();
    if (!_isPersonal) {
      if (title.isEmpty) return;
      if (_selected.isEmpty) return;
    }
    if (_nativeMediaPermission()) {
      final statuses = await [Permission.camera, Permission.microphone].request();
      if (!mounted) return;
      if (statuses[Permission.camera] != PermissionStatus.granted ||
          statuses[Permission.microphone] != PermissionStatus.granted) {
        showErrorSnack(context, UiText.t(context, 'Kamera tidak dapat dimulai'));
        return;
      }
    }
    await _refreshPreflight();
    if (!mounted) return;
    setState(() => _starting = true);
    final editing = _editingLive;
    try {
      final body = _isPersonal && editing == null
          ? <String, dynamic>{
              'title': title,
              'comments_enabled': _commentsEnabled,
            }
          : <String, dynamic>{
              'title': title,
              'description': _description.text.trim(),
              'service_ids': _selected.toList(),
              'cover_media_id': _coverMediaId,
              'comments_enabled': _commentsEnabled,
              'visibility': _visibility,
              if (_scheduledAt != null)
                'scheduled_at': _scheduledAt!.toUtc().toIso8601String(),
            };
      final api = context.read<AuthStore>().api;
      if (editing != null) {
        final id = editing['live_id'];
        if (id is! int) throw Exception('Live tidak ditemukan.');
        await api.post('live/$id/update', body, _accountId.toString());
        if (mounted) Navigator.of(context).pop(true);
        return;
      }
      final data = await api.post(
        'live',
        body,
        _accountId.toString(),
      );
      if (!mounted) return;
      final live = data['live'] is Map
          ? Map<String, dynamic>.from(data['live'] as Map)
          : null;
      if (live == null) throw Exception('Live gagal dibuat.');
      unawaited(_clearDraft());
      if ('${live['status']}' == 'scheduled') {
        final message = UiText.t(context, 'Live dijadwalkan.');
        final messenger = ScaffoldMessenger.of(context);
        if (mounted) Navigator.of(context).pop(true);
        messenger.showSnackBar(SnackBar(content: Text(message)));
        return;
      }
      setState(() => _starting = false);
      await _s.startSession(
        api: api,
        accountData: widget.account,
        liveData: live,
      );
    } catch (error) {
      if (mounted) {
        setState(() => _starting = false);
        showErrorSnack(context, error);
      }
    } finally {
      if (mounted) setState(() => _starting = false);
    }
  }

  void _sendLike() {
    _s.addLike();
  }

  Widget _likeButton() {
    return LiveLikeButton(
      count: _likeCount,
      onTap: _sendLike,
      size: 44,
    );
  }

  Future<void> _sendComment() async {
    final text = _comment.text.trim();
    if (text.isEmpty) return;
    _comment.clear();
    try {
      await _s.sendComment(text);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _deleteComment(Map<String, dynamic> comment) async {
    try {
      await _s.deleteComment(comment);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _showCommentMenu(Map<String, dynamic> comment) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              dense: true,
              leading: Icon(Icons.delete_outline, color: context.sekitar.danger),
              title: Text(UiText.t(sheetContext, 'Hapus komentar')),
              onTap: () {
                Navigator.of(sheetContext).pop();
                _deleteComment(comment);
              },
            ),
            if (comment['user_id'] is int)
              ListTile(
                dense: true,
                leading: Icon(Icons.block, color: context.sekitar.danger),
                title: Text(UiText.t(sheetContext, 'Blokir pengguna ini')),
                subtitle: Text(
                  UiText.t(
                    sheetContext,
                    'Pengguna tidak bisa mengirim komentar di live ini.',
                  ),
                  style: const TextStyle(fontSize: 11),
                ),
                onTap: () {
                  Navigator.of(sheetContext).pop();
                  _banCommentUser(comment);
                },
              ),
          ],
        ),
      ),
    );
  }

  Future<void> _banCommentUser(Map<String, dynamic> comment) async {
    final userId = comment['user_id'];
    if (userId is! int) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text(UiText.t(dialogContext, 'Blokir pengguna ini?')),
        content: Text(
          '${comment['display_name'] ?? ''}',
          style: const TextStyle(fontSize: 13),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Blokir')),
          ),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    try {
      await _s.banUser(userId);
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text(UiText.t(context, 'Pengguna diblokir.'))),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openModeration() async {
    final live = _s.live ?? _live ?? const <String, dynamic>{};
    var slow = (live['slow_mode_seconds'] as num?)?.toInt() ?? 0;
    final words = TextEditingController(
      text: '${live['blocked_words'] ?? ''}',
    );
    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (dialogContext, setDialogState) => AlertDialog(
          title: Text(UiText.t(dialogContext, 'Moderasi komentar')),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  UiText.t(dialogContext, 'Mode lambat'),
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final option in const [0, 5, 10, 30, 60])
                      ChoiceChip(
                        label: Text(
                          option == 0
                              ? UiText.t(dialogContext, 'Mati')
                              : '$option ${UiText.t(dialogContext, 'dtk')}',
                          style: const TextStyle(fontSize: 12),
                        ),
                        selected: slow == option,
                        onSelected: (_) =>
                            setDialogState(() => slow = option),
                      ),
                  ],
                ),
                const SizedBox(height: 4),
                Text(
                  UiText.t(
                    dialogContext,
                    'Penonton harus menunggu sebelum komentar berikutnya.',
                  ),
                  style: TextStyle(
                    fontSize: 10.5,
                    color: Theme.of(dialogContext).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: words,
                  maxLines: 2,
                  maxLength: 500,
                  decoration: InputDecoration(
                    labelText: UiText.t(dialogContext, 'Kata terlarang'),
                    hintText: UiText.t(
                      dialogContext,
                      'Pisahkan dengan koma, mis. judi, spam',
                    ),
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
    final wordsValue = words.text.trim();
    words.dispose();
    if (saved != true || !mounted) return;
    try {
      await _s.updateModeration(
        slowModeSeconds: slow,
        blockedWords: wordsValue,
      );
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(UiText.t(context, 'Pengaturan moderasi disimpan.')),
          ),
        );
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _pinProduct(Map<String, dynamic> product) async {
    try {
      await _s.pinProduct(product);
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _unpinProduct() async {
    try {
      await _s.unpinProduct();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    }
  }

  Future<void> _openProductSheet() async {
    if (_products.isEmpty) return;
    final pinnedId = _pinned?['service_id'] as int?;
    final chosen = await showModalBottomSheet<Map<String, dynamic>>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LiveProductPickerSheet(
        products: _products,
        pinnedServiceId: pinnedId,
      ),
    );
    if (chosen == null || !mounted) return;
    if (chosen['service_id'] == pinnedId) {
      await _unpinProduct();
    } else {
      await _pinProduct(chosen);
    }
  }

  Future<void> _toggleMute() async {
    await _s.toggleMute();
  }

  Future<void> _switchCamera() async {
    await _s.switchCamera();
  }

  Future<void> _shareLive() async {
    final live = _live;
    if (live == null) return;
    final title = '${live['title'] ?? ''}';
    final text = '${UiText.t(context, 'Tonton live {0} di ByDerr sekarang!', [
          title
        ])}\nhttps://byderr.com';
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.share_outlined),
              title: Text(UiText.t(sheetContext, 'Bagikan')),
              subtitle:
                  Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await Share.share(text, subject: title);
              },
            ),
            ListTile(
              leading: const Icon(Icons.link_outlined),
              title: Text(UiText.t(sheetContext, 'Salin tautan')),
              onTap: () async {
                Navigator.of(sheetContext).pop();
                await Clipboard.setData(ClipboardData(text: text));
                if (!mounted) return;
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(
                    content: Text(UiText.t(context, 'Tautan disalin.')),
                  ),
                );
              },
            ),
          ],
        ),
      ),
    );
  }

  void _minimizeLive() {
    Navigator.of(context).maybePop();
  }

  Future<void> _endLive() async {
    final live = _live;
    final id = live?['live_id'];
    if (id is! int) return;
    final confirm = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AppAlertDialog(
        title: Text(UiText.t(dialogContext, 'Akhiri live?')),
        content: Text(
          UiText.t(dialogContext, 'Siaran akan berhenti untuk semua penonton.'),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: Text(UiText.t(dialogContext, 'Batal')),
          ),
          AppDangerButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: Text(UiText.t(dialogContext, 'Ya, akhiri')),
          ),
        ],
      ),
    );
    if (confirm != true || !mounted) return;
    setState(() => _endingLive = true);
    Map<String, dynamic>? finalLive;
    try {
      finalLive = await _s.endLive();
    } catch (error) {
      _endingLive = false;
      if (mounted) showErrorSnack(context, error);
      return;
    }
    if (!mounted) return;
    final summary = finalLive ?? _live;
    if (summary != null) {
      await showLiveSummaryDialog(context, summary);
    }
    if (mounted) Navigator.of(context).pop(true);
  }

  Future<void> _pickSchedule() async {
    final now = DateTime.now();
    final initial = _scheduledAt ?? now.add(const Duration(minutes: 30));
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: now,
      lastDate: now.add(const Duration(days: 365)),
    );
    if (date == null || !mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null || !mounted) return;
    final picked =
        DateTime(date.year, date.month, date.day, time.hour, time.minute);
    if (picked.isBefore(DateTime.now().add(const Duration(seconds: 30)))) {
      showErrorSnack(
        context,
        Exception(UiText.t(context, 'Jadwal live harus di masa depan.')),
      );
      return;
    }
    setState(() => _scheduledAt = picked);
  }

  String _formatSchedule(BuildContext context) {
    final dt = _scheduledAt;
    if (dt == null) return '';
    final loc = MaterialLocalizations.of(context);
    final date = loc.formatMediumDate(dt);
    final time = loc.formatTimeOfDay(
      TimeOfDay.fromDateTime(dt),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(context),
    );
    return '$date · $time';
  }

  Future<void> _openPromotions() async {
    final live = _live;
    final id = live?['live_id'];
    if (live == null || id is! int) return;
    List<Map<String, dynamic>> parseList(dynamic raw) {
      return (raw as List? ?? const [])
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => LivePromotionsSheet(
        liveId: id,
        accountId: '$_accountId',
        products: _products,
        flashSales: parseList(live['flash_sales']),
        vouchers: parseList(live['vouchers']),
        onLiveUpdated: (fresh) {
          _s.applyLivePayload(fresh);
        },
      ),
    );
  }

  Map<String, dynamic>? _flashFor(Map<String, dynamic>? product) {
    if (product == null) return null;
    final serviceId = product['service_id'];
    final sales = _live?['flash_sales'];
    if (sales is! List) return null;
    for (final item in sales) {
      if (item is Map &&
          item['service_id'] == serviceId &&
          item['active'] == true) {
        return Map<String, dynamic>.from(item);
      }
    }
    return null;
  }

  List<int> _coverCandidates() {
    final ids = <int>[];
    final avatar = widget.account['avatar_media_id'];
    if (avatar is int && avatar > 0) ids.add(avatar);
    for (final product in _services) {
      final id = product['image_media_id'];
      if (id is int && id > 0 && !ids.contains(id)) ids.add(id);
    }
    return ids;
  }

  void _setQuickSchedule(int minutes) {
    final now = DateTime.now();
    final picked = now.add(Duration(minutes: minutes));
    setState(() {
      _scheduledAt = DateTime(
        picked.year,
        picked.month,
        picked.day,
        picked.hour,
        picked.minute,
      );
    });
    _queueDraftSave();
  }

  Widget _coverOption(BuildContext context, int? id) {
    final scheme = Theme.of(context).colorScheme;
    final token = context.read<AuthStore>().api.accessToken;
    final selected = _coverMediaId == id;
    final child = id == null
        ? Container(
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  scheme.primary.withValues(alpha: 0.86),
                  const Color(0xFF0F172A),
                ],
              ),
            ),
            alignment: Alignment.center,
            child:
                const Icon(Icons.auto_awesome, color: Colors.white, size: 22),
          )
        : AppNetworkImage(
            url: AppConfig.absoluteUrl('/api/v1/media/$id'),
            headers: token == null || token.isEmpty
                ? null
                : {'Authorization': 'Bearer $token'},
            fit: BoxFit.cover,
            lowQuality: true,
            thumbnailWidth: 140,
          );
    return Tooltip(
      message: id == null ? UiText.t(context, 'Otomatis') : '',
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: () {
          setState(() => _coverMediaId = id);
          _queueDraftSave();
        },
        child: Container(
          width: 54,
          height: 54,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(
              color: selected ? scheme.primary : scheme.outlineVariant,
              width: selected ? 2.5 : 1,
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: child,
        ),
      ),
    );
  }

  Widget _coverPicker(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final ids = _coverCandidates();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          UiText.t(context, 'Cover live'),
          style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 6),
        SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Row(
            children: [
              _coverOption(context, null),
              for (final id in ids) ...[
                const SizedBox(width: 8),
                _coverOption(context, id),
              ],
              if (ids.isEmpty) ...[
                const SizedBox(width: 8),
                Text(
                  UiText.t(context, 'Otomatis'),
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ],
          ),
        ),
      ],
    );
  }

  Widget _previewCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final token = context.read<AuthStore>().api.accessToken;
    final products = _services
        .where((item) => _selected.contains(item['service_id']))
        .toList();
    Map<String, dynamic>? lead;
    if (products.isNotEmpty) {
      lead = products.first;
    } else if (_services.isNotEmpty) {
      lead = _services.first;
    }
    int? imageId = _coverMediaId;
    if (imageId == null && lead != null && lead['image_media_id'] is int) {
      final id = lead['image_media_id'] as int;
      if (id > 0) imageId = id;
    }
    if (imageId == null && widget.account['avatar_media_id'] is int) {
      final id = widget.account['avatar_media_id'] as int;
      if (id > 0) imageId = id;
    }
    final title = _title.text.trim();
    final hostName = '${widget.account['display_name'] ?? ''}';
    final price = lead == null
        ? null
        : ((lead['discount_price'] as num?) ?? (lead['price'] as num?));
    final currency = lead == null
        ? '${widget.account['currency_code'] ?? 'IDR'}'
        : '${lead['currency'] ?? 'IDR'}';
    return Container(
      height: 148,
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: scheme.outlineVariant),
      ),
      clipBehavior: Clip.antiAlias,
      child: Stack(
        fit: StackFit.expand,
        children: [
          if (imageId != null)
            AppNetworkImage(
              url: AppConfig.absoluteUrl('/api/v1/media/$imageId'),
              headers: token == null || token.isEmpty
                  ? null
                  : {'Authorization': 'Bearer $token'},
              fit: BoxFit.cover,
              lowQuality: true,
              thumbnailWidth: 700,
            )
          else
            DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [
                    scheme.primary.withValues(alpha: 0.9),
                    const Color(0xFF0F172A),
                  ],
                ),
              ),
            ),
          Positioned.fill(
            child: DecoratedBox(
              decoration: BoxDecoration(
                gradient: LinearGradient(
                  begin: Alignment.topCenter,
                  end: Alignment.bottomCenter,
                  stops: const [0, 0.45, 1],
                  colors: [
                    Colors.black.withValues(alpha: 0.4),
                    Colors.transparent,
                    Colors.black.withValues(alpha: 0.8),
                  ],
                ),
              ),
            ),
          ),
          const Positioned(left: 10, top: 10, child: LiveBadge(compact: true)),
          Positioned(
            left: 10,
            right: 10,
            bottom: 10,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  title.isEmpty ? UiText.t(context, 'Judul live') : title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 14,
                    fontWeight: FontWeight.w800,
                    shadows: [Shadow(color: Colors.black54, blurRadius: 4)],
                  ),
                ),
                const SizedBox(height: 4),
                Row(
                  children: [
                    LiveAvatar(host: widget.account, radius: 10),
                    const SizedBox(width: 5),
                    Expanded(
                      child: Text(
                        hostName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    if (price != null)
                      Text(
                        formatMoney(currency, price),
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11.5,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _preflightRow(
    BuildContext context,
    IconData icon,
    String label,
    bool ok, {
    String? notReadyLabel,
  }) {
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 1),
      child: Row(
        children: [
          Icon(icon, size: 15, color: scheme.onSurfaceVariant),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              label,
              style: const TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
          Icon(
            ok ? Icons.check_circle : Icons.error_outline,
            size: 15,
            color: ok ? context.sekitar.success : context.sekitar.danger,
          ),
          const SizedBox(width: 4),
          Text(
            ok
                ? UiText.t(context, 'Siap')
                : (notReadyLabel ?? UiText.t(context, 'Belum diizinkan')),
            style: TextStyle(
              fontSize: 10.5,
              fontWeight: FontWeight.w700,
              color: ok ? context.sekitar.success : context.sekitar.danger,
            ),
          ),
        ],
      ),
    );
  }

  Widget _preflightCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final needsPermission = !_cameraGranted || !_micGranted;
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 4, 10, 6),
      decoration: BoxDecoration(
        color: scheme.primaryContainer.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.fact_check_outlined, size: 17, color: scheme.primary),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  UiText.t(context, 'Periksa sebelum siaran'),
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w800,
                    color: scheme.primary,
                  ),
                ),
              ),
              TextButton(
                onPressed: needsPermission
                    ? _requestPreflightPermissions
                    : _refreshPreflight,
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  minimumSize: const Size(0, 32),
                ),
                child: Text(
                  needsPermission
                      ? UiText.t(context, 'Izinkan')
                      : UiText.t(context, 'Periksa ulang'),
                  style: const TextStyle(fontSize: 11.5),
                ),
              ),
            ],
          ),
          _preflightRow(
            context,
            Icons.videocam_outlined,
            UiText.t(context, 'Kamera'),
            _cameraGranted,
          ),
          _preflightRow(
            context,
            Icons.mic_none_rounded,
            UiText.t(context, 'Mikrofon'),
            _micGranted,
          ),
          _preflightRow(
            context,
            Icons.wifi_rounded,
            UiText.t(context, 'Internet'),
            _networkOnline,
            notReadyLabel: UiText.t(context, 'Terputus'),
          ),
        ],
      ),
    );
  }

  List<Map<String, dynamic>> _filteredProducts() {
    final query = _productQuery.trim().toLowerCase();
    if (query.isEmpty) return _services;
    return _services.where((item) {
      final fields = [
        '${item['name'] ?? ''}',
        '${item['category'] ?? ''}',
        '${item['sku'] ?? ''}',
        '${item['description'] ?? ''}',
      ];
      return fields.any((field) => field.toLowerCase().contains(query));
    }).toList();
  }

  Future<void> _openCatalogManager() async {
    await _saveDraft();
    if (!mounted) return;
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => BusinessManageScreen(accountId: _accountId),
      ),
    );
    if (mounted) await _loadServices();
  }

  Widget _productSection(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    if (_loadingServices) {
      return const Padding(
        padding: EdgeInsets.all(18),
        child: Center(child: CircularProgressIndicator()),
      );
    }
    if (_services.isEmpty) {
      return Card(
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            children: [
              Icon(
                Icons.inventory_2_outlined,
                size: 34,
                color: scheme.onSurfaceVariant,
              ),
              const SizedBox(height: 8),
              Text(
                UiText.t(context, 'Belum ada produk aktif'),
                style: TextStyle(color: scheme.onSurfaceVariant),
              ),
              const SizedBox(height: 10),
              FilledButton.tonalIcon(
                onPressed: _openCatalogManager,
                icon: const Icon(Icons.inventory_2_outlined, size: 18),
                label: Text(UiText.t(context, 'Kelola katalog')),
              ),
            ],
          ),
        ),
      );
    }
    final filtered = _filteredProducts();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(
                UiText.t(context, 'Pilih produk untuk live'),
                style: const TextStyle(
                  fontSize: 13.5,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
            Text(
              UiText.t(context, '{0} produk dipilih', ['${_selected.length}']),
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.w700,
                color: scheme.primary,
              ),
            ),
          ],
        ),
        const SizedBox(height: 6),
        TextField(
          controller: _productSearch,
          decoration: InputDecoration(
            hintText: UiText.t(context, 'Cari produk…'),
            prefixIcon: const Icon(Icons.search_rounded, size: 20),
            suffixIcon: _productQuery.isEmpty
                ? null
                : IconButton(
                    onPressed: () {
                      _productSearch.clear();
                    },
                    icon: const Icon(Icons.close_rounded, size: 18),
                  ),
            isDense: true,
            border: OutlineInputBorder(
              borderRadius: BorderRadius.circular(16),
            ),
          ),
        ),
        const SizedBox(height: 4),
        Row(
          children: [
            TextButton.icon(
              onPressed: () {
                setState(() => _selected
                  ..clear()
                  ..addAll(_services.map((item) => item['service_id'] as int)));
                _queueDraftSave();
              },
              icon: const Icon(Icons.select_all_rounded, size: 17),
              label: Text(
                UiText.t(context, 'Pilih semua'),
                style: const TextStyle(fontSize: 11.5),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
            TextButton.icon(
              onPressed: () {
                setState(() => _selected.clear());
                _queueDraftSave();
              },
              icon: const Icon(Icons.deselect_rounded, size: 17),
              label: Text(
                UiText.t(context, 'Kosongkan'),
                style: const TextStyle(fontSize: 11.5),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
            const Spacer(),
            TextButton.icon(
              onPressed: _openCatalogManager,
              icon: const Icon(Icons.settings_outlined, size: 16),
              label: Text(
                UiText.t(context, 'Kelola katalog'),
                style: const TextStyle(fontSize: 11.5),
              ),
              style: TextButton.styleFrom(
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 6),
              ),
            ),
          ],
        ),
        if (_selected.isEmpty)
          Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Text(
              UiText.t(context, 'Pilih minimal satu produk.'),
              style: TextStyle(
                fontSize: 11.5,
                fontWeight: FontWeight.w600,
                color: scheme.error,
              ),
            ),
          ),
        Container(
          constraints: const BoxConstraints(maxHeight: 292),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: scheme.outlineVariant),
          ),
          clipBehavior: Clip.antiAlias,
          child: filtered.isEmpty
              ? Padding(
                  padding: const EdgeInsets.all(18),
                  child: Center(
                    child: Text(
                      UiText.t(context, 'Tidak ada produk'),
                      style: TextStyle(color: scheme.onSurfaceVariant),
                    ),
                  ),
                )
              : ListView.separated(
                  shrinkWrap: true,
                  padding: EdgeInsets.zero,
                  itemCount: filtered.length,
                  separatorBuilder: (_, __) =>
                      Divider(height: 1, color: scheme.outlineVariant),
                  itemBuilder: (context, index) {
                    final item = filtered[index];
                    final id = item['service_id'] as int;
                    final checked = _selected.contains(id);
                    final price = (item['discount_price'] as num?) ??
                        (item['price'] as num? ?? 0);
                    final original = item['price'] as num?;
                    final hasDiscount = original != null && original > price;
                    final stock = item['track_stock'] == true
                        ? '${UiText.t(context, 'Stok')} ${item['stock_quantity'] ?? 0}'
                        : '';
                    return InkWell(
                      onTap: () {
                        setState(() {
                          if (checked) {
                            _selected.remove(id);
                          } else {
                            _selected.add(id);
                          }
                        });
                        _queueDraftSave();
                      },
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(4, 6, 10, 6),
                        child: Row(
                          children: [
                            Checkbox(
                              value: checked,
                              visualDensity: VisualDensity.compact,
                              onChanged: (value) {
                                setState(() {
                                  if (value == true) {
                                    _selected.add(id);
                                  } else {
                                    _selected.remove(id);
                                  }
                                });
                                _queueDraftSave();
                              },
                            ),
                            LiveProductThumb(product: item, size: 44),
                            const SizedBox(width: 9),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${item['name'] ?? ''}',
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12.5,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                  const SizedBox(height: 2),
                                  Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          formatMoney(
                                            '${item['currency'] ?? 'IDR'}',
                                            price,
                                          ),
                                          maxLines: 1,
                                          overflow: TextOverflow.ellipsis,
                                          style: TextStyle(
                                            fontSize: 11.5,
                                            fontWeight: FontWeight.w800,
                                            color: scheme.primary,
                                          ),
                                        ),
                                      ),
                                      if (hasDiscount) ...[
                                        const SizedBox(width: 5),
                                        Flexible(
                                          child: Text(
                                            formatMoney(
                                              '${item['currency'] ?? 'IDR'}',
                                              original,
                                            ),
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: scheme.onSurfaceVariant,
                                              decoration:
                                                  TextDecoration.lineThrough,
                                            ),
                                          ),
                                        ),
                                      ],
                                      if (stock.isNotEmpty) ...[
                                        const SizedBox(width: 6),
                                        Flexible(
                                          child: Text(
                                            stock,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: TextStyle(
                                              fontSize: 10,
                                              color: scheme.onSurfaceVariant,
                                            ),
                                          ),
                                        ),
                                      ],
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
      ],
    );
  }

  Widget _settingsCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          SwitchListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            secondary:
                Icon(Icons.chat_bubble_outline_rounded, color: scheme.primary),
            title: Text(
              UiText.t(context, 'Izinkan komentar'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            value: _commentsEnabled,
            onChanged: (value) {
              setState(() => _commentsEnabled = value);
              _queueDraftSave();
            },
          ),
          Divider(height: 1, color: scheme.outlineVariant),
          ListTile(
            dense: true,
            contentPadding: const EdgeInsets.symmetric(horizontal: 12),
            leading: Icon(Icons.public_rounded, color: scheme.primary),
            title: Text(
              UiText.t(context, 'Audiens'),
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
            trailing: DropdownButton<String>(
              value: _visibility,
              underline: const SizedBox.shrink(),
              items: [
                DropdownMenuItem(
                  value: 'public',
                  child: Text(UiText.t(context, 'Publik')),
                ),
                DropdownMenuItem(
                  value: 'contacts',
                  child: Text(UiText.t(context, 'Kontak')),
                ),
              ],
              onChanged: (value) {
                if (value == null) return;
                setState(() => _visibility = value);
                _queueDraftSave();
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _scheduleCard(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Card(
      margin: EdgeInsets.zero,
      child: Column(
        children: [
          ListTile(
            leading: Icon(Icons.event_outlined, color: scheme.primary),
            title: Text(
              _scheduledAt == null
                  ? UiText.t(context, 'Jadwalkan live')
                  : _formatSchedule(context),
              style:
                  const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700),
            ),
            subtitle: _scheduledAt == null
                ? Text(UiText.t(context, 'Pilih jadwal live'))
                : null,
            trailing: _scheduledAt == null
                ? const Icon(Icons.chevron_right)
                : IconButton(
                    tooltip: UiText.t(context, 'Hapus'),
                    onPressed: () {
                      setState(() => _scheduledAt = null);
                      _queueDraftSave();
                    },
                    icon: const Icon(Icons.close),
                  ),
            onTap: _pickSchedule,
          ),
          if (_scheduledAt == null)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    for (final minutes in const [15, 30, 60])
                      ActionChip(
                        visualDensity: VisualDensity.compact,
                        label: Text(
                          '+$minutes ${UiText.t(context, 'Menit')}',
                          style: const TextStyle(fontSize: 11),
                        ),
                        onPressed: () => _setQuickSchedule(minutes),
                      ),
                  ],
                ),
              ),
            )
          else
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  UiText.t(
                    context,
                    'Penonton bisa mengingatkan; host mendapat notifikasi saat waktunya tiba.',
                  ),
                  style: TextStyle(
                    fontSize: 11,
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _personalSetupBody(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final name = '${widget.account['display_name'] ?? ''}';
    final submitButton = FilledButton.icon(
      onPressed: _canSubmit ? _startLive : null,
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(46)),
      icon: _starting
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.videocam_outlined),
      label: Text(UiText.t(context, 'Mulai siaran')),
    );
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
      children: [
        Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 560),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    LiveAvatar(host: widget.account, radius: 18),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14.5,
                              fontWeight: FontWeight.w800,
                            ),
                          ),
                          Text(
                            UiText.t(context, 'Siaran langsung'),
                            style: TextStyle(
                              fontSize: 11.5,
                              color: scheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                _preflightCard(context),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: scheme.surfaceContainerLow,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: scheme.outlineVariant),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(Icons.bolt_rounded, size: 16, color: scheme.primary),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          UiText.t(
                            context,
                            'Tidak perlu mengisi apa pun. Siaran langsung tayang ke kontak, akun yang diikuti, dan sekitar 2 km.',
                          ),
                          style: TextStyle(
                            fontSize: 12,
                            height: 1.3,
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 10),
                submitButton,
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _setupBody(BuildContext context) {
    if (_isPersonal) return _personalSetupBody(context);
    final scheme = Theme.of(context).colorScheme;
    final name = '${widget.account['display_name'] ?? ''}';
    final editing = _editingLive != null;
    final scheduleSelected = _scheduledAt != null;
    final titleEmpty = _title.text.trim().isEmpty;
    final accountRow = Row(
      children: [
        LiveAvatar(host: widget.account, radius: 20),
        const SizedBox(width: 10),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                name,
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w800,
                ),
              ),
              Text(
                UiText.t(context, 'Siaran langsung'),
                style: TextStyle(
                  fontSize: 11.5,
                  color: scheme.onSurfaceVariant,
                ),
              ),
            ],
          ),
        ),
      ],
    );
    final titleField = TextField(
      controller: _title,
      maxLength: 150,
      onChanged: (_) {
        if (!_titleTouched) setState(() => _titleTouched = true);
      },
      decoration: InputDecoration(
        labelText: UiText.t(context, 'Judul live'),
        prefixIcon: const Icon(Icons.title),
        errorText: (_titleTouched || _showValidation) && titleEmpty
            ? UiText.t(context, 'Judul live wajib diisi.')
            : null,
      ),
    );
    final descField = TextField(
      controller: _description,
      maxLines: 3,
      maxLength: 500,
      decoration: InputDecoration(
        labelText: UiText.t(context, 'Deskripsi (opsional)'),
        alignLabelWithHint: true,
      ),
    );
    final submitButton = FilledButton.icon(
      onPressed: _canSubmit ? _startLive : null,
      icon: _starting
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(
              editing
                  ? Icons.save_outlined
                  : (scheduleSelected
                      ? Icons.event_available_outlined
                      : Icons.videocam_outlined),
            ),
      label: Text(
        UiText.t(
          context,
          editing
              ? 'Simpan perubahan'
              : (scheduleSelected ? 'Jadwalkan live' : 'Mulai siaran'),
        ),
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final wide = constraints.maxWidth >= 840 &&
            MediaQuery.orientationOf(context) == Orientation.landscape;
        if (!wide) {
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
            children: [
              accountRow,
              const SizedBox(height: 10),
              _previewCard(context),
              const SizedBox(height: 10),
              _coverPicker(context),
              const SizedBox(height: 12),
              _preflightCard(context),
              const SizedBox(height: 12),
              titleField,
              const SizedBox(height: 4),
              descField,
              const SizedBox(height: 4),
              _productSection(context),
              const SizedBox(height: 12),
              _settingsCard(context),
              const SizedBox(height: 10),
              _scheduleCard(context),
              const SizedBox(height: 14),
              submitButton,
            ],
          );
        }
        return Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 1180),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(
                  child: ListView(
                    padding: const EdgeInsets.fromLTRB(20, 14, 16, 24),
                    children: [
                      accountRow,
                      const SizedBox(height: 10),
                      _previewCard(context),
                      const SizedBox(height: 10),
                      _coverPicker(context),
                      const SizedBox(height: 12),
                      _preflightCard(context),
                      const SizedBox(height: 12),
                      titleField,
                      const SizedBox(height: 4),
                      descField,
                    ],
                  ),
                ),
                VerticalDivider(width: 1, color: scheme.outlineVariant),
                Expanded(
                  child: Column(
                    children: [
                      Expanded(
                        child: ListView(
                          padding: const EdgeInsets.fromLTRB(16, 14, 20, 16),
                          children: [
                            _productSection(context),
                            const SizedBox(height: 12),
                            _settingsCard(context),
                            const SizedBox(height: 10),
                            _scheduleCard(context),
                          ],
                        ),
                      ),
                      SafeArea(
                        top: false,
                        child: Padding(
                          padding: const EdgeInsets.fromLTRB(16, 8, 20, 12),
                          child: SizedBox(
                            width: double.infinity,
                            child: submitButton,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _statPill(IconData icon, String value, String label, {Color? color}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: color ?? Colors.white70),
          const SizedBox(width: 4),
          Text(
            value,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(width: 3),
          Text(
            label,
            style: const TextStyle(color: Colors.white70, fontSize: 11),
          ),
        ],
      ),
    );
  }

  Widget _connectionPill() {
    final connected = _streamConnected && _streamError == null;
    final hasError = _streamError != null;
    final color = connected
        ? context.sekitar.success
        : hasError
            ? context.sekitar.danger
            : context.sekitar.warningBright;
    final label = connected
        ? UiText.t(context, 'Terhubung')
        : hasError
            ? UiText.t(context, 'Terputus')
            : UiText.t(context, 'Menghubungkan…');
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.42),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: color.withValues(alpha: 0.55)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 6.5,
            height: 6.5,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 4),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11,
              fontWeight: FontWeight.w700,
            ),
          ),
        ],
      ),
    );
  }

  Widget _joinToggleChip() {
    final active = _allowJoin;
    final label = active
        ? UiText.t(context, 'Gabung dibuka')
        : UiText.t(context, 'Gabung ditutup');
    return Tooltip(
      message: active
          ? UiText.t(context, 'Tutup gabung penonton')
          : UiText.t(context, 'Izinkan penonton gabung'),
      child: Material(
        color: Colors.transparent,
        child: InkWell(
          borderRadius: BorderRadius.circular(14),
          onTap: () => _setAllowJoin(!active),
          child: ConstrainedBox(
            constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
            child: Center(
              child: Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                decoration: BoxDecoration(
                  color: active
                      ? const Color(0xFF0D9488).withValues(alpha: 0.85)
                      : Colors.black.withValues(alpha: 0.42),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      active ? Icons.group : Icons.group_off_outlined,
                      size: 15,
                      color: Colors.white,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      label,
                      style: const TextStyle(
                        color: Colors.white,
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _joinRequestsCard() {
    final requests = _joinRequests();
    if (requests.isEmpty) return const SizedBox.shrink();
    return Container(
      constraints: const BoxConstraints(maxWidth: 360),
      padding: const EdgeInsets.fromLTRB(10, 8, 6, 8),
      decoration: BoxDecoration(
        color: const Color(0xFF0B0D12).withValues(alpha: 0.93),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: Colors.white.withValues(alpha: 0.14)),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            UiText.t(context, 'Permintaan gabung'),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 11.5,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 2),
          for (final request in requests.take(3)) _joinRequestRow(request),
          if (requests.length > 3)
            Padding(
              padding: const EdgeInsets.only(top: 2),
              child: Text(
                '+${requests.length - 3}',
                style: const TextStyle(
                  color: Colors.white70,
                  fontSize: 10.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _joinRequestRow(Map<String, dynamic> request) {
    final id = request['guest_id'] is int ? request['guest_id'] as int : -1;
    final name = '${request['display_name'] ?? ''}'.trim();
    final handle = '${request['handle'] ?? ''}'.trim();
    final busy = _guestActionBusy.contains(id);
    return Row(
      children: [
        LiveAvatar(host: request, radius: 13),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                name.isEmpty ? UiText.t(context, 'Pengguna') : name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 12,
                  fontWeight: FontWeight.w700,
                ),
              ),
              if (handle.isNotEmpty)
                Text(
                  '@$handle',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: Colors.white60, fontSize: 10),
                ),
            ],
          ),
        ),
        if (busy)
          const Padding(
            padding: EdgeInsets.symmetric(horizontal: 14),
            child: SizedBox(
              width: 16,
              height: 16,
              child: CircularProgressIndicator(
                strokeWidth: 2,
                color: Colors.white,
              ),
            ),
          )
        else ...[
          IconButton(
            tooltip: UiText.t(context, 'Tolak'),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            padding: EdgeInsets.zero,
            onPressed: () => _decideGuest(id, false),
            icon: const Icon(Icons.close_rounded,
                color: Color(0xFFFCA5A5), size: 20),
          ),
          IconButton(
            tooltip: UiText.t(context, 'Terima'),
            visualDensity: VisualDensity.compact,
            constraints: const BoxConstraints.tightFor(width: 36, height: 36),
            padding: EdgeInsets.zero,
            onPressed: () => _decideGuest(id, true),
            icon: Icon(Icons.check_rounded,
                color: context.sekitar.success, size: 20),
          ),
        ],
      ],
    );
  }

  Widget _roundControl({
    required IconData icon,
    required VoidCallback onPressed,
    String? tooltip,
    Color? color,
    Color? background,
  }) {
    return Tooltip(
      message: tooltip ?? '',
      child: Material(
        color: background ?? Colors.black.withValues(alpha: 0.34),
        shape: const CircleBorder(),
        child: InkWell(
          customBorder: const CircleBorder(),
          onTap: onPressed,
          child: SizedBox(
            width: 44,
            height: 44,
            child: Icon(icon, color: color ?? Colors.white, size: 21),
          ),
        ),
      ),
    );
  }

  Widget _micButton() {
    return _roundControl(
      icon: _muted ? Icons.mic_off : Icons.mic,
      tooltip: UiText.t(context, _muted ? 'Aktifkan mic' : 'Bisu mic'),
      color: _muted ? const Color(0xFFFCA5A5) : Colors.white,
      background: _muted
          ? context.sekitar.dangerOverlay.withValues(alpha: 0.88)
          : Colors.black.withValues(alpha: 0.34),
      onPressed: _toggleMute,
    );
  }

  Widget _topBar({
    bool showEnd = true,
    bool showVideoControls = true,
    bool showShare = true,
  }) {
    final live = _live!;
    final title = '${live['title'] ?? ''}';
    return Row(
      children: [
        IconButton(
          tooltip: UiText.t(context, 'Kembali'),
          onPressed: _minimizeLive,
          visualDensity: VisualDensity.compact,
          padding: EdgeInsets.zero,
          constraints: const BoxConstraints(minWidth: 44, minHeight: 44),
          icon: const Icon(Icons.arrow_back, color: Colors.white),
        ),
        const LiveBadge(),
        const SizedBox(width: 7),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w800,
                  fontSize: 14,
                ),
              ),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.remove_red_eye_outlined,
                        size: 13.5, color: Colors.white70),
                    const SizedBox(width: 3),
                    Text(
                      liveViewerLabel(context, _viewerCount),
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                      ),
                    ),
                    const SizedBox(width: 6),
                    const Icon(Icons.timer_outlined,
                        size: 13.5, color: Colors.white70),
                    const SizedBox(width: 2),
                    LiveDurationText(
                      startedAt: _startedAtOf(live),
                      alwaysHours: true,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
        if (showEnd) ...[
          const SizedBox(width: 4),
          _roundControl(
            icon: Icons.shield_outlined,
            tooltip: UiText.t(context, 'Moderasi komentar'),
            onPressed: _openModeration,
          ),
        ],
        if (showShare) ...[
          const SizedBox(width: 4),
          _roundControl(
            icon: Icons.share_outlined,
            tooltip: UiText.t(context, 'Bagikan'),
            onPressed: _shareLive,
          ),
        ],
        if (showVideoControls) ...[
          const SizedBox(width: 4),
          _roundControl(
            icon: Icons.cameraswitch,
            tooltip: UiText.t(context, 'Ganti kamera'),
            onPressed: _switchCamera,
          ),
          const SizedBox(width: 4),
          _micButton(),
        ],
        if (showEnd) ...[
          const SizedBox(width: 4),
          _roundControl(
            icon: Icons.stop_circle_outlined,
            tooltip: UiText.t(context, 'Akhiri Live'),
            color: context.sekitar.onDangerContainer,
            background: context.sekitar.dangerOverlay.withValues(alpha: 0.85),
            onPressed: _endLive,
          ),
        ],
      ],
    );
  }

  Widget _errorBanner() {
    if (_streamError == null) return const SizedBox.shrink();
    return Container(
      padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
      decoration: BoxDecoration(
        color: context.sekitar.dangerOverlay.withValues(alpha: 0.94),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          const Icon(Icons.error_outline, color: Colors.white, size: 17),
          const SizedBox(width: 7),
          Expanded(
            child: Text(
              _streamError!,
              style: const TextStyle(color: Colors.white, fontSize: 11.5),
            ),
          ),
          TextButton(
            onPressed: () => _s.retryCamera(),
            style: TextButton.styleFrom(
              foregroundColor: Colors.white,
              visualDensity: VisualDensity.compact,
              padding: const EdgeInsets.symmetric(horizontal: 8),
            ),
            child: Text(UiText.t(context, 'Coba lagi')),
          ),
        ],
      ),
    );
  }

  Widget _pinnedArea({required bool compact}) {
    if (_isPersonal || _products.isEmpty) return const SizedBox.shrink();
    final pinned = _pinned;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        Row(
          children: [
            const Spacer(),
            TextButton.icon(
              onPressed: _openPromotions,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 28),
              ),
              icon: const Icon(Icons.local_offer_outlined, size: 14),
              label: Text(
                UiText.t(context, 'Promo'),
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
            TextButton.icon(
              onPressed: _openProductSheet,
              style: TextButton.styleFrom(
                foregroundColor: Colors.white,
                visualDensity: VisualDensity.compact,
                padding: const EdgeInsets.symmetric(horizontal: 7),
                minimumSize: const Size(0, 28),
              ),
              icon: const Icon(Icons.grid_view_rounded, size: 14),
              label: Text(
                UiText.t(context, 'Semua produk'),
                style:
                    const TextStyle(fontSize: 11, fontWeight: FontWeight.w700),
              ),
            ),
          ],
        ),
        if (pinned != null)
          LivePinnedProductCard(
            product: pinned,
            label: UiText.t(context, 'Produk disematkan'),
            flashSale: _flashFor(pinned),
            onTap: _openProductSheet,
            trailing: IconButton(
              tooltip: UiText.t(context, 'Lepas sematan'),
              onPressed: _unpinProduct,
              visualDensity: VisualDensity.compact,
              icon: const Icon(Icons.push_pin, color: Colors.black54, size: 19),
            ),
          ),
        if (compact) const SizedBox(height: 4),
      ],
    );
  }

  Widget _commentArea() {
    if (_live?['comments_enabled'] == false) {
      return Row(
        children: [
          Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 8),
              child: Text(
                UiText.t(context, 'Komentar dimatikan.'),
                style: const TextStyle(color: Colors.white60, fontSize: 12),
              ),
            ),
          ),
          const SizedBox(width: 4),
          _likeButton(),
        ],
      );
    }
    return _commentInput();
  }

  Widget _commentInput() {
    return Row(
      children: [
        Expanded(
          child: TextField(
            controller: _comment,
            style: const TextStyle(color: Colors.white),
            textInputAction: TextInputAction.send,
            onSubmitted: (_) => _sendComment(),
            decoration: InputDecoration(
              hintText: UiText.t(context, 'Tulis komentar…'),
              hintStyle: const TextStyle(color: Colors.white60),
              filled: true,
              fillColor: Colors.white.withValues(alpha: 0.16),
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 8,
              ),
              border: OutlineInputBorder(
                borderRadius: BorderRadius.circular(22),
                borderSide: BorderSide.none,
              ),
            ),
          ),
        ),
        const SizedBox(width: 2),
        IconButton(
          tooltip: UiText.t(context, 'Kirim komentar'),
          constraints: const BoxConstraints.tightFor(width: 44, height: 44),
          padding: EdgeInsets.zero,
          onPressed: _sendComment,
          icon: const Icon(Icons.send, color: Colors.white),
        ),
        const SizedBox(width: 4),
        _likeButton(),
      ],
    );
  }

  Widget _statsRow({required bool wrap, bool includeParticipants = false}) {
    final items = [
      if (includeParticipants && _joinedGuests().isNotEmpty)
        _participantsPill(),
      if (!_isPersonal) ...[
        _statPill(
          Icons.shopping_bag_outlined,
          '$_orderCount',
          UiText.t(context, 'Order dari live'),
          color: context.sekitar.success,
        ),
        _statPill(
          Icons.payments_outlined,
          formatMoney(_currency, _gmv),
          '',
          color: context.sekitar.warning,
        ),
      ],
      if (_peakViewerCount > 0 && _peakViewerCount > _viewerCount)
        _statPill(
          Icons.trending_up,
          '$_peakViewerCount',
          UiText.t(context, 'Penonton puncak'),
          color: context.sekitar.info,
        ),
    ];
    if (wrap) {
      return Wrap(spacing: 6, runSpacing: 6, children: items);
    }
    return SingleChildScrollView(
      scrollDirection: Axis.horizontal,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      child: Row(
        children: [
          for (var i = 0; i < items.length; i++) ...[
            if (i > 0) const SizedBox(width: 6),
            items[i],
          ],
        ],
      ),
    );
  }

  Widget _phoneBottomPanel({
    required bool solid,
    required int commentMaxHeight,
  }) {
    final content = Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      mainAxisSize: MainAxisSize.min,
      children: [
        _pinnedArea(compact: true),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: commentMaxHeight.toDouble()),
          child: LiveCommentList(
            comments: _comments,
            recentOrders: _recentOrders,
            joinedCounts: _joinedCounts,
            canModerate: true,
            onDeleteComment: _showCommentMenu,
          ),
        ),
        const SizedBox(height: 4),
        _commentArea(),
      ],
    );
    if (solid) {
      return Container(
        decoration: BoxDecoration(
          color: const Color(0xFF0B0D12),
          border: Border(
            top: BorderSide(color: Colors.white.withValues(alpha: 0.10)),
          ),
        ),
        padding: const EdgeInsets.fromLTRB(12, 6, 12, 6),
        child: SafeArea(top: false, child: content),
      );
    }
    return Container(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 6),
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.transparent,
            Colors.black.withValues(alpha: 0.86),
          ],
        ),
      ),
      child: SafeArea(top: false, child: content),
    );
  }

  Widget _buildPhoneBroadcast(BuildContext context, Widget preview) {
    final live = _live!;
    final topPad = MediaQuery.paddingOf(context).top;
    final hasGuests = _joinedGuests().isNotEmpty;
    // In meeting mode reserve the control rows so video tiles never sit
    // under the header, and put comments below the stage instead of over it.
    final stageTopInset = topPad + 96;
    return Stack(
      fit: StackFit.expand,
      children: [
        if (hasGuests)
          Column(
            children: [
              Expanded(
                child: Padding(
                  padding: EdgeInsets.only(top: stageTopInset),
                  child: ClipRect(
                    child: _broadcastStage(context, preview),
                  ),
                ),
              ),
              _phoneBottomPanel(solid: true, commentMaxHeight: 68),
            ],
          )
        else
          Positioned.fill(child: _broadcastStage(context, preview)),
        Positioned(
          left: 0,
          right: 0,
          top: 0,
          child: Container(
            padding: EdgeInsets.fromLTRB(6, topPad + 4, 8, 6),
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Colors.black54, Colors.transparent],
              ),
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                _topBar(showShare: false),
                Padding(
                  padding: const EdgeInsets.only(left: 4),
                  child: Row(
                    children: [
                      _connectionPill(),
                      const SizedBox(width: 6),
                      _joinToggleChip(),
                      const SizedBox(width: 2),
                      _roundControl(
                        icon: Icons.share_outlined,
                        tooltip: UiText.t(context, 'Bagikan'),
                        onPressed: _shareLive,
                      ),
                      const SizedBox(width: 2),
                      Expanded(
                        child: _statsRow(
                          wrap: false,
                          includeParticipants: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        if (_streamError != null)
          Positioned(
            left: 10,
            right: 10,
            top: topPad + 86,
            child: _errorBanner(),
          ),
        Positioned(
          left: 10,
          right: 10,
          top: topPad + 106,
          child: Align(
            alignment: Alignment.centerLeft,
            child: _hostGuestsOverlay(),
          ),
        ),
        if (!hasGuests)
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _phoneBottomPanel(
              solid: false,
              commentMaxHeight: 96,
            ),
          ),
        if ('${live['status']}' != 'live')
          const Center(
            child: Text(
              'Live berakhir',
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
      ],
    );
  }

  Widget _buildTabletBroadcast(BuildContext context, Widget preview) {
    final live = _live!;
    final topPad = MediaQuery.paddingOf(context).top;
    final sideWidth = MediaQuery.sizeOf(context).width >= 1100 ? 400.0 : 360.0;
    return Row(
      children: [
        Expanded(
          child: Stack(
            fit: StackFit.expand,
            children: [
              _broadcastStage(context, preview),
              Positioned(
                left: 12,
                right: 12,
                top: topPad + 10,
                child: Row(
                  children: [
                    const LiveBadge(),
                    const SizedBox(width: 7),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.black.withValues(alpha: 0.42),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.timer_outlined,
                              size: 13, color: Colors.white70),
                          const SizedBox(width: 3),
                          LiveDurationText(
                            startedAt: _startedAtOf(live),
                            alwaysHours: true,
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Spacer(),
                    _roundControl(
                      icon: Icons.cameraswitch,
                      tooltip: UiText.t(context, 'Ganti kamera'),
                      onPressed: _switchCamera,
                    ),
                    const SizedBox(width: 6),
                    _micButton(),
                  ],
                ),
              ),
              if (_streamError != null)
                Positioned(
                  left: 14,
                  right: 14,
                  top: topPad + 58,
                  child: _errorBanner(),
                ),
              Positioned(
                left: 12,
                right: 12,
                top: topPad + 96,
                child: Align(
                  alignment: Alignment.centerLeft,
                  child: _hostGuestsOverlay(),
                ),
              ),
            ],
          ),
        ),
        Container(
          width: sideWidth,
          decoration: BoxDecoration(
            color: const Color(0xFF0B0D12),
            border: Border(
              left: BorderSide(color: Colors.white.withValues(alpha: 0.08)),
            ),
          ),
          child: SafeArea(
            left: false,
            child: Column(
              children: [
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 4, 8, 2),
                  child: _topBar(showVideoControls: false),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 2),
                  child: Row(
                    children: [
                      _connectionPill(),
                      const SizedBox(width: 6),
                      _joinToggleChip(),
                      if (_joinedGuests().isNotEmpty) ...[
                        const SizedBox(width: 6),
                        _participantsPill(),
                      ],
                      const Spacer(),
                      Text(
                        liveViewerLabel(context, _viewerCount),
                        style: const TextStyle(
                          color: Colors.white70,
                          fontSize: 11,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 4, 12, 4),
                  child: _statsRow(wrap: true),
                ),
                const Divider(color: Colors.white12, height: 1),
                Padding(
                  padding: const EdgeInsets.fromLTRB(12, 6, 12, 0),
                  child: _pinnedArea(compact: false),
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(12, 2, 12, 0),
                    child: LiveCommentList(
                      comments: _comments,
                      recentOrders: _recentOrders,
                      joinedCounts: _joinedCounts,
                      canModerate: true,
                      onDeleteComment: _showCommentMenu,
                      expanded: true,
                      padding: const EdgeInsets.only(bottom: 4),
                    ),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(8, 0, 8, 6),
                  child: _commentArea(),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _broadcastBody(BuildContext context, Widget preview) {
    final size = MediaQuery.sizeOf(context);
    final tabletLandscape = size.width >= 840 && size.width > size.height;
    return Stack(
      fit: StackFit.expand,
      children: [
        ColoredBox(
          color: Colors.black,
          child: tabletLandscape
              ? _buildTabletBroadcast(context, preview)
              : _buildPhoneBroadcast(context, preview),
        ),
        Positioned.fill(
          child: LiveLikeOverlay(
            controller: _heartController,
            startBottom: 40,
            startRight: 34,
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final tabletLandscape = size.width >= 840 && size.width > size.height;
    // The preview is passed as ListenableBuilder.child so the 3-second live
    // poll (comments/stats) never rebuilds the camera Texture and flashes it.
    return ListenableBuilder(
      listenable: _s,
      child: _HostVideoPreview(glass: tabletLandscape),
      builder: (context, preview) {
        final live = (_s.isActive || _endingLive) ? _live : null;
        return Scaffold(
          backgroundColor: live == null ? null : Colors.black,
          appBar: live == null
              ? AppBar(
                  title: Text(UiText.t(context, 'Mulai Live')),
                  actions: [
                    if (_editingLive == null && !_isPersonal)
                      TextButton(
                        onPressed: () => _saveDraft(showSnack: true),
                        child: Text(UiText.t(context, 'Simpan draf')),
                      ),
                  ],
                )
              : null,
          body: live == null
              ? _setupBody(context)
              : _broadcastBody(context, preview!),
        );
      },
    );
  }
}

class _HostVideoPreview extends StatelessWidget {
  const _HostVideoPreview({required this.glass});

  final bool glass;

  @override
  Widget build(BuildContext context) {
    return HostLivePreview(room: LiveHostService.instance.room);
  }
}
