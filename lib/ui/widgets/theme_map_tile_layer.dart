import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';

/// Shared Google Maps tile layer for all maps.
///
/// Uses the public Google road-map tile endpoint (no API key). The map is kept
/// light in both light and dark app themes; Google's POI badge icons are hidden
/// with `apistyle` while roads and street labels remain.
class ThemeMapTileLayer extends StatelessWidget {
  const ThemeMapTileLayer({super.key});

  static const _url =
      'https://mt{s}.google.com/vt/lyrs=m&x={x}&y={y}&z={z}&hl=id'
      '&apistyle=s.t%3A2%7Cp.v%3Aoff';
  static const _subdomains = ['0', '1', '2', '3'];

  @override
  Widget build(BuildContext context) {
    return TileLayer(
      urlTemplate: _url,
      subdomains: _subdomains,
      maxZoom: 20,
      // Fewer off-screen tiles kept in memory (default 2/1 keeps a wide ring
      // of decoded 256 px tiles alive after panning).
      keepBuffer: 1,
      panBuffer: 0,
      userAgentPackageName: 'com.kamal.sekitarin',
    );
  }
}
