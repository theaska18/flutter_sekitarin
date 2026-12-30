import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../../l10n/ui_text.dart';
import '../../services/location_service.dart';
import '../../state/last_location.dart';
import '../widgets/theme_map_tile_layer.dart';
import '../theme.dart';
import '../widgets/fluent/app_scaffold.dart';

class LocationPickerScreen extends StatefulWidget {
  const LocationPickerScreen({super.key, this.initial});

  final LatLng? initial;

  @override
  State<LocationPickerScreen> createState() => _LocationPickerScreenState();
}

class _LocationPickerScreenState extends State<LocationPickerScreen> {
  late LatLng _center =
      widget.initial ?? LastLocation.cached ?? const LatLng(-2.5, 118);
  bool get _hasStart => widget.initial != null || LastLocation.cached != null;
  LatLng? _selected;
  final _mapController = MapController();

  @override
  void initState() {
    super.initState();
    _selected = widget.initial;
    _centerCurrent();
  }

  Future<void> _centerCurrent() async {
    final known = await LocationService.lastKnown();
    final fresh = known ?? await LocationService.quick();
    if (fresh == null || !mounted) return;
    final point = fresh.point;
    LastLocation.save(point);
    setState(() {
      _center = point;
      _selected ??= point;
    });
    try {
      _mapController.move(point, 15);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),

        title: Text(UiText.t(context, 'Pilih titik tujuan')),
      ),
      body: Stack(
        children: [
          FlutterMap(
            mapController: _mapController,
            options: MapOptions(
              initialCenter: _center,
              initialZoom: _hasStart ? 15 : 5,
              minZoom: 4,
              onTap: (_, point) => setState(() => _selected = point),
            ),
            children: [
              const ThemeMapTileLayer(),
              if (_selected != null)
                MarkerLayer(
                  markers: [
                    Marker(
                      point: _selected!,
                      width: 44,
                      height: 44,
                      child: Icon(
                        FluentIcons.map_pin,
                        size: 44,
                        color: context.sekitar.danger,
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
            child: Card(
              margin: EdgeInsets.zero,
              padding: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Text(
                  _selected == null
                      ? UiText.t(
                          context,
                          'Ketuk peta untuk memilih titik tujuan.',
                        )
                      : '${_selected!.latitude.toStringAsFixed(5)}, ${_selected!.longitude.toStringAsFixed(5)}',
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    color: FluentTheme.of(
                      context,
                    ).resources.textFillColorSecondary,
                  ),
                ),
              ),
            ),
          ),
          Positioned(
            left: 16,
            right: 16,
            bottom: 20,
            child: FilledButton(
              onPressed: _selected == null
                  ? null
                  : () => Navigator.of(context).pop(_selected),
              child: Text(UiText.t(context, 'Gunakan titik ini')),
            ),
          ),
          Positioned(
            left: 12,
            bottom: 82,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              color: const Color(0xB3FFFFFF),
              child: const Text(
                '© OpenStreetMap contributors',
                style: TextStyle(fontSize: 10),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
