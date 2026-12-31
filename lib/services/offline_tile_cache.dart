import 'dart:async';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';

/// Disk-backed map tile cache used by [OfflineTileProvider].
///
/// Tiles are stored in the app support directory so areas that have been
/// viewed or explicitly downloaded still render without an internet
/// connection.
class OfflineTileCache {
  OfflineTileCache._();

  static Directory? _dir;
  static final Map<String, Uint8List> _memory = {};
  static const int _memoryLimit = 120;
  static http.Client? _client;

  static http.Client get _http => _client ??= http.Client();

  static Future<Directory> _directory() async {
    if (_dir != null && await _dir!.exists()) return _dir!;
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}/offline_tiles');
    if (!await dir.exists()) await dir.create(recursive: true);
    _dir = dir;
    return dir;
  }

  static String _key(String url) {
    var hash = 5381;
    for (final code in url.codeUnits) {
      hash = ((hash * 33) + code) & 0x7fffffff;
    }
    return hash.toRadixString(16);
  }

  static Future<File> _fileFor(String url) async {
    final dir = await _directory();
    return File('${dir.path}/${_key(url)}.tile');
  }

  static Future<Uint8List?> read(String url) async {
    final memory = _memory[url];
    if (memory != null) return memory;
    try {
      final file = await _fileFor(url);
      if (await file.exists()) {
        final bytes = await file.readAsBytes();
        if (bytes.isNotEmpty) {
          if (_memory.length >= _memoryLimit) {
            _memory.remove(_memory.keys.first);
          }
          _memory[url] = bytes;
          return bytes;
        }
      }
    } catch (_) {}
    return null;
  }

  static Future<void> write(String url, Uint8List bytes) async {
    if (bytes.isEmpty) return;
    if (_memory.length >= _memoryLimit) {
      _memory.remove(_memory.keys.first);
    }
    _memory[url] = bytes;
    try {
      final file = await _fileFor(url);
      await file.writeAsBytes(bytes, flush: false);
    } catch (_) {}
  }

  static Future<Uint8List?> fetch(String url) async {
    try {
      final response = await _http
          .get(Uri.parse(url), headers: {
            'User-Agent': 'com.kamal.sekitarin',
          })
          .timeout(const Duration(seconds: 12));
      if (response.statusCode == 200 && response.bodyBytes.isNotEmpty) {
        await write(url, response.bodyBytes);
        return response.bodyBytes;
      }
    } catch (_) {}
    return null;
  }

  /// Returns a cached tile, or downloads it (with an optional fallback URL).
  static Future<Uint8List?> readOrFetch(
    String url, {
    String? fallbackUrl,
  }) async {
    final cached = await read(url);
    if (cached != null) return cached;
    var bytes = await fetch(url);
    if (bytes != null) return bytes;
    if (fallbackUrl != null && fallbackUrl.isNotEmpty) {
      bytes = await fetch(fallbackUrl);
      if (bytes != null) {
        await write(url, bytes);
        return bytes;
      }
    }
    return null;
  }

  /// Downloads all tiles covering a circle around [center] for common zoom
  /// levels. Returns the number of tiles downloaded or already cached.
  static Future<int> prefetchArea({
    required double lat,
    required double lng,
    required double radiusKm,
    void Function(int done, int total)? onProgress,
    bool Function()? isCancelled,
  }) async {
    final zooms = radiusKm <= 1.5
        ? const [12, 13, 14, 15, 16, 17]
        : const [11, 12, 13, 14, 15, 16];
    final tiles = <(int z, int x, int y)>[];
    final latDelta = radiusKm / 111.32;
    final lngDelta =
        radiusKm / (111.32 * math.max(0.2, math.cos(lat * math.pi / 180)));
    for (final z in zooms) {
      final n = 1 << z;
      int xt(double lon) => ((lon + 180) / 360 * n).floor().clamp(0, n - 1);
      int yt(double la) {
        final rad = la * math.pi / 180;
        final value =
            (1 - math.log(math.tan(rad) + 1 / math.cos(rad)) / math.pi) /
                2 *
                n;
        return value.floor().clamp(0, n - 1);
      }

      final x1 = xt(lng - lngDelta);
      final x2 = xt(lng + lngDelta);
      final y1 = yt(lat + latDelta);
      final y2 = yt(lat - latDelta);
      for (var x = x1; x <= x2; x++) {
        for (var y = y1; y <= y2; y++) {
          tiles.add((z, x, y));
        }
      }
    }
    // Keep the download bounded on huge radii/high latitudes.
    const maxTiles = 420;
    final selected = tiles.length > maxTiles
        ? tiles.sublist(0, maxTiles)
        : tiles;
    var done = 0;
    const concurrency = 6;
    var cursor = 0;
    Future<void> worker() async {
      while (cursor < selected.length &&
          !(isCancelled?.call() ?? false)) {
        final index = cursor++;
        final (z, x, y) = selected[index];
        final (url, fallback) = tileUrlsFor(z, x, y);
        final cached = await read(url);
        if (cached == null) {
          final bytes = await readOrFetch(url, fallbackUrl: fallback);
          if (bytes == null) {
            // try plain OSM as a secondary fallback for offline use
            await readOrFetch(fallback);
          }
        }
        if (isCancelled?.call() ?? false) break;
        done++;
        onProgress?.call(done, selected.length);
      }
    }

    await Future.wait([for (var i = 0; i < concurrency; i++) worker()]);
    return done;
  }

  static String _subdomain(int x, int y) => ((x + y) % 4).toString();

  /// Google road-map URL + OSM fallback matching [ThemeMapTileLayer].
  static (String, String) tileUrlsFor(int z, int x, int y) {
    final s = _subdomain(x, y);
    final google = 'https://mt$s.google.com/vt/lyrs=m&x=$x&y=$y&z=$z&hl=id'
        '&apistyle=s.t%3A2%7Cp.v%3Aoff';
    final osm = 'https://tile.openstreetmap.org/$z/$x/$y.png';
    return (google, osm);
  }

  static Future<int> cachedTileCount() async {
    try {
      final dir = await _directory();
      var count = 0;
      await for (final entity in dir.list()) {
        if (entity is File && entity.path.endsWith('.tile')) count++;
      }
      return count;
    } catch (_) {
      return 0;
    }
  }
}

class _OfflineTileImage extends ImageProvider<_OfflineTileImage> {
  const _OfflineTileImage(this.url, this.fallbackUrl, this.headers);

  final String url;
  final String? fallbackUrl;
  final Map<String, String> headers;

  @override
  Future<_OfflineTileImage> obtainKey(ImageConfiguration configuration) =>
      SynchronousFuture<_OfflineTileImage>(this);

  @override
  ImageStreamCompleter loadImage(
    _OfflineTileImage key,
    ImageDecoderCallback decode,
  ) {
    return MultiFrameImageStreamCompleter(
      codec: _loadAsync(key, decode),
      scale: 1,
      debugLabel: key.url,
    );
  }

  Future<ui.Codec> _loadAsync(
    _OfflineTileImage key,
    ImageDecoderCallback decode,
  ) async {
    final bytes = await OfflineTileCache.readOrFetch(
      key.url,
      fallbackUrl: key.fallbackUrl,
    );
    if (bytes == null) {
      throw Exception('Tile belum tersimpan offline');
    }
    final buffer = await ui.ImmutableBuffer.fromUint8List(bytes);
    return decode(buffer);
  }

  @override
  bool operator ==(Object other) =>
      other is _OfflineTileImage && other.url == url;

  @override
  int get hashCode => url.hashCode;
}

/// Tile provider that reads from [OfflineTileCache] and downloads missing
/// tiles to disk, so previously viewed/downloaded areas work offline.
class OfflineTileProvider extends TileProvider {
  OfflineTileProvider({super.headers});

  static OfflineTileProvider? _instance;
  static OfflineTileProvider get instance => _instance ??= OfflineTileProvider();

  @override
  ImageProvider getImage(TileCoordinates coordinates, TileLayer options) {
    final url = getTileUrl(coordinates, options);
    String? fallback;
    try {
      fallback = getTileFallbackUrl(coordinates, options);
    } catch (_) {
      fallback = null;
    }
    return _OfflineTileImage(url, fallback, headers);
  }
}
