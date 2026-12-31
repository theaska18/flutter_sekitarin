import 'dart:async';

import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';
import 'package:provider/provider.dart';

import '../../services/direction_service.dart';
import '../../services/location_service.dart';
import '../../state/auth_store.dart';
import '../../l10n/generated/app_localizations.dart';
import '../../l10n/ui_text.dart';
import '../common.dart';
import '../map/directions_screen.dart';
import 'group_map_members_screen.dart';
import '../settings/settings_screen.dart';
import '../widgets/theme_map_tile_layer.dart';
import '../widgets/app_dialog.dart';
import '../theme.dart';
import 'package:fluent_ui/fluent_ui.dart';
import '../widgets/fluent/app_scaffold.dart';
import '../widgets/fluent/app_dialogs.dart';

class GroupMapScreen extends StatefulWidget {
  const GroupMapScreen({
    super.key,
    required this.conversationId,
    required this.title,
  });

  final int conversationId;
  final String title;

  @override
  State<GroupMapScreen> createState() => _GroupMapScreenState();
}

class _GroupMapScreenState extends State<GroupMapScreen> {
  final _mapController = MapController();
  List<Map<String, dynamic>> _locations = [];
  bool _loading = true;
  bool _sharing = false;
  bool _busy = false;
  bool _stoppingAll = false;
  bool _fitted = false;
  int? _selectedUserId;
  LatLng _center = const LatLng(-6.9147, 107.6098);
  Timer? _poll;
  late final AuthStore _auth;

  @override
  void initState() {
    super.initState();
    _auth = context.read<AuthStore>();
    _centerOnMe();
    _load();
    _poll = Timer.periodic(const Duration(seconds: 10), (_) => _load());
    _auth.addListener(_onAuthChanged);
  }

  @override
  void dispose() {
    _auth.removeListener(_onAuthChanged);
    _poll?.cancel();
    super.dispose();
  }

  void _onAuthChanged() {
    if (!mounted) return;
    if ((!_auth.backgroundLocation || !_auth.locationConsent) &&
        _sharing &&
        !_stoppingAll) {
      _stopAllShares();
    }
  }

  Future<void> _centerOnMe() async {
    final position = await LocationService.current();
    if (!mounted || position == null) return;
    final target = LatLng(position.latitude, position.longitude);
    setState(() => _center = target);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _mapController.move(target, 15);
    });
  }

  Future<void> _load() async {
    try {
      final data = await context.read<AuthStore>().api.get(
            'conversations/${widget.conversationId}/live-location',
          );
      if (!mounted) return;
      final items = data is Map && data['data'] is List
          ? (data['data'] as List)
              .whereType<Map>()
              .map((item) => Map<String, dynamic>.from(item))
              .toList()
          : <Map<String, dynamic>>[];
      final myId = context.read<AuthStore>().user?['user_id'];
      final mine = items.where((item) => item['user_id'] == myId).toList();
      setState(() {
        _locations = items;
        _sharing = mine.isNotEmpty;
      });
      if (!_fitted && items.isNotEmpty) {
        _fitted = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _fitAll(items);
        });
      }
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  void _fitAll(List<Map<String, dynamic>> items) {
    final points = <LatLng>[
      for (final item in items)
        LatLng(
          (item['lat'] as num).toDouble(),
          (item['lng'] as num).toDouble(),
        ),
    ];
    if (points.isEmpty) return;
    if (points.length == 1) {
      _mapController.move(points.first, 16);
      return;
    }
    _mapController.fitCamera(
      CameraFit.bounds(
        bounds: LatLngBounds.fromPoints(points),
        padding: const EdgeInsets.fromLTRB(44, 96, 44, 130),
        maxZoom: 17,
      ),
    );
  }

  Future<void> _stopAllShares() async {
    if (_stoppingAll) return;
    _stoppingAll = true;
    final auth = context.read<AuthStore>();
    try {
      await auth.api.delete('me/live-locations');
      if (mounted) setState(() => _sharing = false);
      await _load();
    } catch (_) {
      // The server expires shares anyway; keep the local state off.
    } finally {
      _stoppingAll = false;
    }
  }

  Future<void> _toggleShare() async {
    if (_busy) return;
    final auth = context.read<AuthStore>();
    final noGps = UiText.t(context, 'Lokasi GPS tidak tersedia.');
    setState(() => _busy = true);
    try {
      if (_sharing) {
        await auth.api.delete(
          'conversations/${widget.conversationId}/live-location',
        );
      } else {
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
        await auth.refresh();
        await _centerOnMe();
      }
      await _load();
    } catch (error) {
      if (mounted) showErrorSnack(context, error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _focusMember(Map<String, dynamic> item) {
    final point = LatLng(
      (item['lat'] as num).toDouble(),
      (item['lng'] as num).toDouble(),
    );
    setState(() => _selectedUserId = item['user_id'] as int?);
    _mapController.move(point, 17);
  }

  Future<void> _directionsTo(Map<String, dynamic> item) async {
    final name = '${item['display_name'] ?? ''}';
    final target = DirectionTarget(
      name: name.isEmpty ? UiText.t(context, 'Anggota') : name,
      lat: (item['lat'] as num).toDouble(),
      lng: (item['lng'] as num).toDouble(),
    );
    final previous = DirectionService.instance.active;
    if (previous != null &&
        (previous.name != target.name ||
            previous.lat != target.lat ||
            previous.lng != target.lng)) {
      final replace = await showAppDialog(context: context, builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            Button(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ));
      if (replace != true) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      FluentPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
    );
  }

  Future<void> _openRealtimeSettings() async {
    await Navigator.of(context).push(
      FluentPageRoute<void>(
        builder: (_) => AppScaffold(appBar: AppBar(leading: Tooltip(
          message: backButtonTooltip(context),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Text(AppLocalizations.of(context).settingsTitle)), body: const SettingsScreen(highlightRealtimeLocation: true)),
      ),
    );
  }

  Future<void> _showMembers() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      FluentPageRoute(
        builder: (_) => GroupMapMembersScreen(
          locations: _locations,
          myUserId: context.read<AuthStore>().user?['user_id'] as int?,
        ),
      ),
    );
    if (!mounted || result == null) return;
    final item = _locations.firstWhere(
      (entry) => entry['user_id'] == result['user_id'],
      orElse: () => const <String, dynamic>{},
    );
    if (item.isEmpty) return;
    if (result['action'] == 'directions') {
      await _directionsTo(item);
    } else {
      _focusMember(item);
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AuthStore>();
    final l10n = AppLocalizations.of(context);
    final realtimeOn = auth.backgroundLocation && auth.locationConsent;
    final myId = auth.user?['user_id'];
    return AppScaffold(appBar: AppBar(leading: Tooltip(
          message: backButtonTooltip(context),
          child: IconButton(
            icon: const Icon(FluentIcons.back),
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ), title: Text(UiText.t(context, 'Peta • {0}', [widget.title])), actions: [
          _iconBtn(tooltip: l10n.groupMapActiveMembers, onPressed: _showMembers, icon: const Icon(FluentIcons.people)),
        ]), body: _loading
          ? const Center(child: ProgressRing())
          : Stack(
              children: [
                FlutterMap(
                  mapController: _mapController,
                  options: MapOptions(
                    initialCenter: _center,
                    initialZoom: 15,
                  ),
                  children: [
                    const ThemeMapTileLayer(),
                    MarkerLayer(
                      markers: [
                        for (final item in _locations)
                          Marker(
                            point: LatLng(
                              (item['lat'] as num).toDouble(),
                              (item['lng'] as num).toDouble(),
                            ),
                            width: 104,
                            height: 48,
                            alignment: Alignment.topCenter,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 6, vertical: 2),
                                  decoration: BoxDecoration(
                                    color: item['user_id'] == _selectedUserId
                                        ? context.sekitar.warningContainer
                                        : Colors.white,
                                    borderRadius: BorderRadius.circular(7),
                                    boxShadow: const [
                                      BoxShadow(
                                          color: Color(0x42000000), blurRadius: 4),
                                    ],
                                  ),
                                  child: Text(
                                    item['user_id'] == myId
                                        ? UiText.t(context, 'Kamu')
                                        : '${item['display_name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 10,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Icon(
                                  FluentIcons.location,
                                  size: item['user_id'] == _selectedUserId
                                      ? 30
                                      : 26,
                                  color: item['user_id'] == myId
                                      ? context.sekitar.info
                                      : item['user_id'] == _selectedUserId
                                          ? context.sekitar.warningStrong
                                          : context.sekitar.successText,
                                ),
                              ],
                            ),
                          ),
                      ],
                    ),
                  ],
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  top: 6,
                  child: Align(
                    alignment: AlignmentDirectional.centerStart,
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 360),
                      child: realtimeOn
                      ? _Surface(color: _schemeOf(context).surface, elevation: 2, shadowColor: const Color(0x42000000), borderRadius: BorderRadius.circular(8), child: GestureDetector(onTap: _showMembers, child: Padding(
                              padding: const EdgeInsets.fromLTRB(8, 4, 6, 4),
                              child: Row(
                                children: [
                                  Icon(
                                    FluentIcons.people,
                                    size: 15,
                                    color:
                                        _schemeOf(context).primary,
                                  ),
                                  const SizedBox(width: 7),
                                  Expanded(
                                    child: Text(
                                      UiText.t(
                                        context,
                                        '{0} anggota membagikan lokasi',
                                        ['${_locations.length}'],
                                      ),
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(FluentIcons.chevron_right, size: 16),
                                ],
                              ),
                            )))
                      : Container(
                            decoration: BoxDecoration(
                              color: warningTone(context).bg,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: warningTone(context).border,
                              ),
                            ),
                            padding: const EdgeInsets.fromLTRB(10, 7, 6, 7),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Icon(FluentIcons.warning,
                                    size: 17,
                                    color: warningTone(context).icon),
                                const SizedBox(width: 7),
                                Expanded(
                                  child: Text(
                                    l10n.groupMapRealtimeOff,
                                    maxLines: 3,
                                    overflow: TextOverflow.ellipsis,
                                    style: TextStyle(
                                      fontSize: 11,
                                      height: 1.3,
                                      color: warningTone(context).title,
                                      fontWeight: FontWeight.w500,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 4),
                                SizedBox(
                                  height: 30,
                                  child: Button(
                                    onPressed: _openRealtimeSettings,
                                    style: ButtonStyle(
                                      foregroundColor: WidgetStatePropertyAll(
                                        warningTone(context).icon,
                                      ),
                                      padding: const WidgetStatePropertyAll(
                                        EdgeInsets.symmetric(horizontal: 8),
                                      ),
                                      shape: WidgetStatePropertyAll(
                                        RoundedRectangleBorder(
                                          borderRadius:
                                              BorderRadius.circular(6),
                                        ),
                                      ),
                                    ),
                                    child: _btnChild(
                                      const Icon(FluentIcons.settings, size: 14),
                                      Text(
                                        l10n.openSettings,
                                        style: const TextStyle(fontSize: 11),
                                      ),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                    ),
                  ),
                ),
                Positioned(
                  right: 14,
                  bottom: 64 + MediaQuery.paddingOf(context).bottom,
                  child: Tooltip(
                    message: UiText.t(context, 'Kembali ke lokasi saya'),
                    child: _Surface(
                      color: _schemeOf(context).surface,
                      elevation: 2,
                      shadowColor: const Color(0x42000000),
                      borderRadius: BorderRadius.circular(21),
                      child: SizedBox(
                        width: 42,
                        height: 42,
                        child: IconButton(
                          icon: const Icon(FluentIcons.location, size: 19),
                          onPressed: _centerOnMe,
                          style: ButtonStyle(
                            padding:
                                const WidgetStatePropertyAll(EdgeInsets.zero),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(21),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                Positioned(
                  left: 12,
                  right: 12,
                  bottom: 14 + MediaQuery.paddingOf(context).bottom,
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 280),
                      child: SizedBox(
                        height: 36,
                        child: FilledButton(
                          onPressed: (_busy || !realtimeOn)
                              ? (realtimeOn ? null : _openRealtimeSettings)
                              : _toggleShare,
                          style: ButtonStyle(
                            padding: const WidgetStatePropertyAll(
                              EdgeInsets.symmetric(horizontal: 14),
                            ),
                            shape: WidgetStatePropertyAll(
                              RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(8),
                              ),
                            ),
                          ),
                          child: _btnChild(
                            Icon(
                              !realtimeOn
                                  ? FluentIcons.settings
                                  : FluentIcons.location,
                              size: 15,
                            ),
                            Flexible(
                              child: Text(
                                !realtimeOn
                                    ? l10n.groupMapEnableRealtimeFirst
                                    : UiText.t(
                                        context,
                                        _sharing
                                            ? 'Berhenti bagikan lokasi'
                                            : 'Bagikan lokasi saya (1 jam)',
                                      ),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(fontSize: 12.5),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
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
  required Widget icon, VoidCallback? onPressed, String? tooltip,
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

class _Surface extends StatelessWidget {
  const _Surface({this.borderRadius, this.child, this.color, this.elevation = 0, this.shadowColor});
  final BorderRadiusGeometry? borderRadius;
  final Widget? child;
  final Color? color;
  final double elevation;
  final Color? shadowColor;
  @override
  Widget build(BuildContext context) {
    final bg = color ?? Colors.transparent;
    BoxDecoration dec;
    dec = BoxDecoration(color: bg, borderRadius: borderRadius);
    if (elevation > 0) {
      dec = dec.copyWith(
        boxShadow: [
          BoxShadow(
            color: (shadowColor ?? Colors.black).withValues(alpha: 0.18),
            blurRadius: elevation * 3,
            offset: Offset(0, elevation / 1.5),
          ),
        ],
      );
    }
    return Container(
      decoration: dec,
      child: child,
    );
  }
}
