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

  Future<void> _centerCurrent({bool forceSelect = false}) async {
    final known = await LocationService.lastKnown();
    final fresh = known ?? await LocationService.quick();
    if (fresh == null || !mounted) return;
    final point = fresh.point;
    LastLocation.save(point);
    setState(() {
      _center = point;
      if (forceSelect) {
        _selected = point;
      } else {
        _selected ??= point;
      }
    });
    try {
      _mapController.move(point, 15);
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    final theme = FluentTheme.of(context);
    final muted = theme.resources.textFillColorSecondary;
    final accent = theme.accentColor.normal;
    final cardColor = Color.alphaBlend(
      theme.cardColor,
      theme.resources.solidBackgroundFillColorBase,
    );
    final borderColor = theme.resources.dividerStrokeColorDefault;

    return AppScaffold(
      appBar: AppBar(
        leading: IconButton(
          iconButtonMode: IconButtonMode.small,
          icon: const Icon(FluentIcons.back),
          onPressed: () => Navigator.of(context).maybePop(),
        ),
        title: Text(
          UiText.t(context, 'Pilih titik tujuan'),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final landscape = constraints.maxWidth > constraints.maxHeight;
          final bottomInset = MediaQuery.viewPaddingOf(context).bottom;
          final buttonBottom = 14 + bottomInset;
          final selected = _selected;

          return Stack(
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
                  if (selected != null)
                    MarkerLayer(
                      markers: [
                        Marker(
                          point: selected,
                          width: 42,
                          height: 42,
                          alignment: Alignment.topCenter,
                          child: Icon(
                            FluentIcons.map_pin,
                            size: 42,
                            color: context.sekitar.danger,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              Positioned(
                left: 0,
                right: 0,
                top: 10,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Container(
                        padding: const EdgeInsets.fromLTRB(10, 8, 12, 8),
                        decoration: BoxDecoration(
                          color: cardColor,
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(color: borderColor),
                          boxShadow: const [
                            BoxShadow(
                              color: Color(0x22000000),
                              blurRadius: 10,
                              offset: Offset(0, 3),
                            ),
                          ],
                        ),
                        child: Row(
                          children: [
                            Icon(
                              selected == null
                                  ? FluentIcons.map_pin
                                  : FluentIcons.location,
                              size: 19,
                              color: selected == null ? muted : accent,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Semantics(
                                liveRegion: true,
                                child: Text(
                                  selected == null
                                      ? UiText.t(
                                          context,
                                          'Ketuk peta untuk memilih titik tujuan.',
                                        )
                                      : '${selected.latitude.toStringAsFixed(5)}, '
                                            '${selected.longitude.toStringAsFixed(5)}',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: selected == null
                                        ? FontWeight.w500
                                        : FontWeight.w700,
                                    color: selected == null
                                        ? muted
                                        : theme.resources.textFillColorPrimary,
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
              ),
              Positioned(
                right: 12,
                top: landscape ? 10 : 62,
                child: Tooltip(
                  message: UiText.t(context, 'Lokasi saya'),
                  child: SizedBox(
                    width: 40,
                    height: 40,
                    child: IconButton(
                      onPressed: () => _centerCurrent(forceSelect: true),
                      icon: Icon(
                        FluentIcons.bullseye_target,
                        size: 18,
                        color: accent,
                      ),
                      style: ButtonStyle(
                        padding: const WidgetStatePropertyAll(EdgeInsets.zero),
                        backgroundColor: WidgetStatePropertyAll(cardColor),
                        shape: WidgetStatePropertyAll(
                          RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(8),
                            side: BorderSide(color: borderColor),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 0,
                right: 0,
                bottom: buttonBottom,
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 420),
                      child: SizedBox(
                        width: double.infinity,
                        height: 42,
                        child: FilledButton(
                          onPressed: selected == null
                              ? null
                              : () => Navigator.of(context).pop(selected),
                          child: Text(UiText.t(context, 'Gunakan titik ini')),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Positioned(
                left: 10,
                bottom: landscape ? 10 + bottomInset : buttonBottom + 50,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: cardColor.withValues(alpha: 0.9),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  child: Text(
                    '© OpenStreetMap contributors',
                    style: TextStyle(fontSize: 10, color: muted),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }

}
