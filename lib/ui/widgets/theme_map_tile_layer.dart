import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import '../../services/offline_tile_cache.dart';

/// Shared Google Maps tile layer for all maps.
///
/// Uses the public Google road-map tile endpoint (no API key). In the dark app
/// theme the tiles are inverted and hue-rotated so the map follows the theme.
/// Google's POI badges are hidden with `apistyle`.
class ThemeMapTileLayer extends StatelessWidget {
  const ThemeMapTileLayer({super.key});

  static const _url =
      'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}&hl=id'
      '&apistyle=s.t%3A2%7Cp.v%3Aoff';
  static const _subdomains = ['0', '1', '2', '3'];

  static const ColorFilter _invert = ColorFilter.matrix(<double>[
    -1,
    0,
    0,
    0,
    255,
    0,
    -1,
    0,
    0,
    255,
    0,
    0,
    -1,
    0,
    255,
    0,
    0,
    0,
    1,
    0,
  ]);

  static const ColorFilter _hueRotate180 = ColorFilter.matrix(<double>[
    -0.574,
    1.430,
    0.144,
    0,
    0,
    0.426,
    0.430,
    0.144,
    0,
    0,
    0.426,
    1.430,
    -0.856,
    0,
    0,
    0,
    0,
    0,
    1,
    0,
  ]);

  /// Lift the very dark inverted tiles so streets remain readable at night.
  static const ColorFilter _brighten = ColorFilter.matrix(<double>[
    1,
    0,
    0,
    0,
    34,
    0,
    1,
    0,
    0,
    34,
    0,
    0,
    1,
    0,
    34,
    0,
    0,
    0,
    1,
    0,
  ]);

  @override
  Widget build(BuildContext context) {
    final dark = FluentTheme.of(context).brightness == Brightness.dark;
    final tiles = TileLayer(
      urlTemplate: _url,
      subdomains: _subdomains,
      // Some Google tiles intermittently fail (grey blocks). Fall back to the
      // free OpenStreetMap tiles so navigation never shows an empty area.
      fallbackUrl: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
      maxZoom: 20,
      // Fewer off-screen tiles kept in memory (default 2/1 keeps a wide ring
      // of decoded 256 px tiles alive after panning).
      keepBuffer: 1,
      panBuffer: 0,
      userAgentPackageName: 'com.kamal.sekitarin',
      tileProvider: kIsWeb ? null : OfflineTileProvider.instance,
    );
    if (!dark) return tiles;
    return ColorFiltered(
      colorFilter: _brighten,
      child: ColorFiltered(
        colorFilter: _hueRotate180,
        child: ColorFiltered(colorFilter: _invert, child: tiles),
      ),
    );
  }
}
