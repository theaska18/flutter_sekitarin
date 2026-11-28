import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Shared Google Maps tile layer for all maps.
///
/// Uses the public Google road-map tile endpoint (no API key). In dark mode
/// the tiles are inverted with flutter_map's color matrix.
class ThemeMapTileLayer extends StatelessWidget {
  const ThemeMapTileLayer({super.key});

  // `apistyle=s.t:2|p.v:off` hides Google's built-in POI badge icons while
  // keeping the road map and street labels.
  static const _url =
      'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}&hl=id'
      '&apistyle=s.t%3A2%7Cp.v%3Aoff';
  static const _subdomains = ['0', '1', '2', '3'];

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return TileLayer(
      urlTemplate: _url,
      subdomains: _subdomains,
      maxZoom: 20,
      userAgentPackageName: 'com.kamal.sekitarin',
      tileBuilder: dark ? darkModeTileBuilder : null,
    );
  }
}
