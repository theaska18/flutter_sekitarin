import 'dart:async';

import 'package:flutter/material.dart';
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
        padding: const EdgeInsets.fromLTRB(48, 150, 48, 190),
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
      final replace = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => AppAlertDialog(
          title: Text(UiText.t(dialogContext, 'Rute sudah aktif')),
          content: Text(
            UiText.t(
              dialogContext,
              'Rute ke {0} sedang aktif. Matikan rute itu dan buat rute baru ke {1}?',
              [previous.name, target.name],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: Text(UiText.t(dialogContext, 'Batal')),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: Text(UiText.t(dialogContext, 'Matikan & ganti')),
            ),
          ],
        ),
      );
      if (replace != true) return;
    }
    DirectionService.instance.start(target);
    if (!mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => DirectionsScreen(target: target)),
    );
  }

  Future<void> _openRealtimeSettings() async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => Scaffold(
          appBar: AppBar(
            title: Text(AppLocalizations.of(context).settingsTitle),
          ),
          body: const SettingsScreen(highlightRealtimeLocation: true),
        ),
      ),
    );
  }

  Future<void> _showMembers() async {
    final result = await Navigator.of(context).push<Map<String, dynamic>>(
      MaterialPageRoute(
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
    return Scaffold(
      appBar: AppBar(
        title: Text(UiText.t(context, 'Peta • {0}', [widget.title])),
        actions: [
          IconButton(
            tooltip: l10n.groupMapActiveMembers,
            onPressed: _showMembers,
            icon: const Icon(Icons.people_alt_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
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
                            width: 110,
                            height: 56,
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
                                          color: Colors.black26, blurRadius: 4),
                                    ],
                                  ),
                                  child: Text(
                                    item['user_id'] == myId
                                        ? UiText.t(context, 'Kamu')
                                        : '${item['display_name'] ?? ''}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 9,
                                      fontWeight: FontWeight.w700,
                                    ),
                                  ),
                                ),
                                Icon(
                                  Icons.location_on,
                                  size: item['user_id'] == _selectedUserId
                                      ? 40
                                      : 34,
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
                  top: 10,
                  child: realtimeOn
                      ? Material(
                          color: Theme.of(context).colorScheme.surface,
                          elevation: 2,
                          shadowColor: Colors.black26,
                          borderRadius: BorderRadius.circular(22),
                          child: InkWell(
                            borderRadius: BorderRadius.circular(22),
                            onTap: _showMembers,
                            child: Padding(
                              padding: const EdgeInsets.fromLTRB(12, 8, 10, 8),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.people_alt_outlined,
                                    size: 18,
                                    color:
                                        Theme.of(context).colorScheme.primary,
                                  ),
                                  const SizedBox(width: 8),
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
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                  const Icon(Icons.chevron_right, size: 18),
                                ],
                              ),
                            ),
                          ),
                        )
                      : Card(
                          color: warningTone(context).bg,
                          child: Padding(
                            padding: const EdgeInsets.fromLTRB(12, 10, 8, 8),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Icon(Icons.warning_amber_rounded,
                                        size: 20,
                                        color: warningTone(context).icon),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Text(
                                        l10n.groupMapRealtimeOff,
                                        style: TextStyle(
                                          fontSize: 12,
                                          height: 1.4,
                                          color: warningTone(context).title,
                                          fontWeight: FontWeight.w500,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                                Align(
                                  alignment: AlignmentDirectional.centerEnd,
                                  child: TextButton.icon(
                                    onPressed: _openRealtimeSettings,
                                    icon: const Icon(Icons.settings_outlined,
                                        size: 18),
                                    label: Text(l10n.openSettings),
                                    style: TextButton.styleFrom(
                                      foregroundColor:
                                          warningTone(context).icon,
                                      minimumSize: const Size(0, 44),
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                ),
                Positioned(
                  right: 16,
                  bottom: 82,
                  child: FloatingActionButton.small(
                    heroTag: 'group-map-my-location',
                    onPressed: _centerOnMe,
                    tooltip: UiText.t(context, 'Kembali ke lokasi saya'),
                    child: const Icon(Icons.my_location),
                  ),
                ),
                Positioned(
                  left: 16,
                  right: 16,
                  bottom: 20,
                  child: FilledButton.icon(
                    onPressed: (_busy || !realtimeOn)
                        ? (realtimeOn ? null : _openRealtimeSettings)
                        : _toggleShare,
                    icon: Icon(
                      !realtimeOn
                          ? Icons.settings_outlined
                          : _sharing
                              ? Icons.location_off
                              : Icons.my_location,
                    ),
                    label: Text(
                      !realtimeOn
                          ? l10n.groupMapEnableRealtimeFirst
                          : UiText.t(
                              context,
                              _sharing
                                  ? 'Berhenti bagikan lokasi'
                                  : 'Bagikan lokasi saya (1 jam)',
                            ),
                    ),
                  ),
                ),
              ],
            ),
    );
  }
}
