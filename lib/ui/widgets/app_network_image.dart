import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:fluent_ui/fluent_ui.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:http/http.dart' as http;
import 'package:path_provider/path_provider.dart';
import 'package:provider/provider.dart';

import '../../core/cache_cipher.dart';
import '../../state/auth_store.dart';

/// Shared network image widget.
///
/// When [persist] is true the image is downloaded once and stored on disk
/// (profile photos and chat images), so it survives app restarts. Feed/post
/// images keep the default in-memory-only behaviour. Small UI images should
/// use [lowQuality] with a small [thumbnailWidth] so they stay light;
/// full-screen viewers use the default (full-resolution) mode.
class AppNetworkImage extends StatefulWidget {
  const AppNetworkImage({
    super.key,
    required this.url,
    this.headers,
    this.width,
    this.height,
    this.fit = BoxFit.cover,
    this.lowQuality = false,
    this.thumbnailWidth = 300,
    this.errorWidget,
    this.persist = false,
    this.showProgress = true,
  });

  final String url;
  final Map<String, String>? headers;
  final double? width;
  final double? height;
  final BoxFit fit;
  final bool lowQuality;
  final int thumbnailWidth;
  final Widget? errorWidget;

  /// Store the bytes on disk (profile photos, chat images) instead of only in
  /// Flutter's in-memory image cache.
  final bool persist;
  final bool showProgress;

  /// Removes a previously persisted image (e.g. when its chat message is
  /// deleted).
  static Future<void> evict(String url, {required int userId}) async {
    if (kIsWeb) return;
    try {
      final base = await getApplicationSupportDirectory();
      final key = sha256.convert(utf8.encode('$url|$userId')).toString();
      final file = File(
        '${base.path}${Platform.pathSeparator}img_cache'
        '${Platform.pathSeparator}$key',
      );
      if (await file.exists()) await file.delete();
    } catch (_) {}
  }

  /// Seeds the in-memory + encrypted disk cache with locally available bytes
  /// (for example a photo that was just sent from this device).
  static Future<void> preload(
    String url,
    Uint8List bytes, {
    required int userId,
  }) =>
      _AppNetworkImageState.preload(url, bytes, userId: userId);

  @override
  State<AppNetworkImage> createState() => _AppNetworkImageState();
}

class _AppNetworkImageState extends State<AppNetworkImage> {
  static const int _maxCacheBytes = 150 * 1024 * 1024;
  static const int _trimToBytes = 120 * 1024 * 1024;
  static const String _keyStorageName = 'sekitar_media_cache_key_v1';
  static final Map<String, Future<Uint8List?>> _inflight = {};
  static final Map<String, Uint8List> _memoryCache = {};
  static int _writes = 0;
  static Uint8List? _mediaKey;
  static bool _mediaKeyTried = false;

  /// AES-256-GCM key for persisted images, stored in secure storage.
  static Future<Uint8List?> _ensureMediaKey() async {
    if (_mediaKey != null) return _mediaKey;
    if (_mediaKeyTried) return null;
    _mediaKeyTried = true;
    try {
      const storage = FlutterSecureStorage();
      final existing = await storage.read(key: _keyStorageName);
      if (existing != null && existing.isNotEmpty) {
        final decoded = base64.decode(existing);
        if (decoded.length == CacheCipher.keyLength) {
          _mediaKey = Uint8List.fromList(decoded);
          return _mediaKey;
        }
      }
      final created = CacheCipher.generateKey();
      await storage.write(key: _keyStorageName, value: base64.encode(created));
      _mediaKey = created;
    } catch (_) {
      // No secure key: display images but never persist plaintext to disk.
      _mediaKey = null;
    }
    return _mediaKey;
  }

  static Future<void> preload(
    String url,
    Uint8List bytes, {
    required int userId,
  }) async {
    if (bytes.isEmpty) return;
    final key = sha256.convert(utf8.encode('$url|$userId')).toString();
    _memoryCache[key] = bytes;
    if (_memoryCache.length > 160) {
      _memoryCache.remove(_memoryCache.keys.first);
    }
    if (kIsWeb) return;
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}${Platform.pathSeparator}img_cache');
      if (!await dir.exists()) await dir.create(recursive: true);
      final file = File('${dir.path}${Platform.pathSeparator}$key');
      final mediaKey = await _ensureMediaKey();
      if (mediaKey != null) {
        final encrypted = await Isolate.run(
          () => CacheCipher.encrypt(mediaKey, bytes),
        );
        await file.writeAsBytes(encrypted, flush: false);
      }
    } catch (_) {}
  }

  Uint8List? _bytes;
  bool _loading = true;
  bool _failed = false;

  @override
  void initState() {
    super.initState();
    if (widget.persist) {
      _load();
    } else {
      _loading = false;
    }
  }

  @override
  void didUpdateWidget(covariant AppNetworkImage oldWidget) {
    super.didUpdateWidget(oldWidget);
    final changed =
        oldWidget.url != widget.url ||
        oldWidget.persist != widget.persist ||
        !_sameHeaders(oldWidget.headers, widget.headers);
    if (!changed) return;
    _bytes = null;
    _failed = false;
    if (widget.persist) {
      _load();
    } else {
      setState(() => _loading = false);
    }
  }

  bool _sameHeaders(Map<String, String>? a, Map<String, String>? b) {
    if (identical(a, b)) return true;
    if (a == null || b == null || a.length != b.length) return false;
    for (final entry in a.entries) {
      if (b[entry.key] != entry.value) return false;
    }
    return true;
  }

  String _cacheKey() {
    var user = 0;
    try {
      user = context.read<AuthStore>().user?['user_id'] as int? ?? 0;
    } catch (_) {}
    final source = '${widget.url}|$user';
    return sha256.convert(utf8.encode(source)).toString();
  }

  Future<Directory> _cacheDir() async {
    final base = await getApplicationSupportDirectory();
    final dir = Directory('${base.path}${Platform.pathSeparator}img_cache');
    if (!await dir.exists()) {
      await dir.create(recursive: true);
    }
    return dir;
  }

  Future<void> _load() async {
    if (!mounted) return;
    setState(() {
      _loading = true;
      _failed = false;
    });
    final key = _cacheKey();
    if (widget.persist) {
      final cachedBytes = _memoryCache.remove(key);
      if (cachedBytes != null && cachedBytes.isNotEmpty) {
        _memoryCache[key] = cachedBytes;
        if (!mounted) return;
        setState(() {
          _bytes = cachedBytes;
          _loading = false;
        });
        return;
      }
    }
    File? file;
    if (!kIsWeb) {
      try {
        final dir = await _cacheDir();
        file = File('${dir.path}${Platform.pathSeparator}$key');
        if (await file.exists()) {
          final raw = await file.readAsBytes();
          Uint8List? bytes;
          if (raw.isNotEmpty) {
            if (CacheCipher.hasMagic(raw)) {
              final key = await _ensureMediaKey();
              bytes = key == null
                  ? null
                  : await Isolate.run(() => CacheCipher.decrypt(key, raw));
              if (bytes == null) {
                // Corrupt/tampered or missing key: drop and redownload.
                try {
                  await file.delete();
                } catch (_) {}
              }
            } else {
              // Legacy plaintext image cache: migrate it to encrypted storage
              // immediately (or delete it when no secure key is available).
              bytes = raw;
              final key = await _ensureMediaKey();
              if (key != null) {
                try {
                  final encrypted = await Isolate.run(
                    () => CacheCipher.encrypt(key, raw),
                  );
                  await file.writeAsBytes(encrypted, flush: false);
                } catch (_) {}
              } else {
                try {
                  await file.delete();
                } catch (_) {}
              }
            }
          }
          if (bytes != null && bytes.isNotEmpty) {
            if (!mounted) return;
            setState(() {
              _bytes = bytes;
              _loading = false;
            });
            return;
          }
        }
      } catch (_) {
        file = null;
      }
    }
    try {
      final target = file;
      final future = _inflight.putIfAbsent(key, () => _download(target));
      final bytes = await future;
      _inflight.remove(key);
      if (!mounted) return;
      if (bytes == null || bytes.isEmpty) {
        setState(() {
          _loading = false;
          _failed = true;
        });
        return;
      }
      if (widget.persist) {
        _memoryCache[key] = bytes;
        if (_memoryCache.length > 160) {
          _memoryCache.remove(_memoryCache.keys.first);
        }
      }
      setState(() {
        _bytes = bytes;
        _loading = false;
      });
    } catch (_) {
      _inflight.remove(key);
      if (!mounted) return;
      setState(() {
        _loading = false;
        _failed = true;
      });
    }
  }

  Future<Uint8List?> _download(File? file) async {
    final uri = Uri.tryParse(widget.url);
    if (uri == null) return null;
    final response = await http
        .get(uri, headers: widget.headers)
        .timeout(const Duration(seconds: 30));
    if (response.statusCode != 200) return null;
    final bytes = response.bodyBytes;
    if (file != null && !kIsWeb) {
      try {
        final key = await _ensureMediaKey();
        if (key != null) {
          final encrypted = await Isolate.run(
            () => CacheCipher.encrypt(key, bytes),
          );
          await file.writeAsBytes(encrypted, flush: false);
          _writes++;
          if (_writes % 40 == 0) {
            unawaited(_trim(file.parent));
          }
        }
      } catch (_) {}
    }
    return bytes;
  }

  /// Keeps the disk cache bounded by deleting the oldest files.
  static Future<void> _trim(Directory dir) async {
    try {
      final files = dir.listSync().whereType<File>().toList();
      var total = 0;
      final entries = <MapEntry<File, int>>[];
      for (final file in files) {
        try {
          final stat = file.statSync();
          total += stat.size;
          entries.add(MapEntry(file, stat.modified.millisecondsSinceEpoch));
        } catch (_) {}
      }
      if (total <= _maxCacheBytes) return;
      entries.sort((a, b) => a.value.compareTo(b.value));
      for (final entry in entries) {
        if (total <= _trimToBytes) break;
        try {
          total -= entry.key.lengthSync();
          entry.key.deleteSync();
        } catch (_) {}
      }
    } catch (_) {}
  }

  Widget _placeholder() {
    final placeholderWidth =
        widget.width ?? widget.height ?? 120;
    final placeholderHeight =
        widget.height ?? widget.width ?? 120;
    return SizedBox(
      width: placeholderWidth,
      height: placeholderHeight,
      child: const ColoredBox(
        color: Color(0x1F000000),
        child: Center(
          child: SizedBox(
            width: 22,
            height: 22,
            child: ProgressRing(strokeWidth: 2),
          ),
        ),
      ),
    );
  }

  Widget _broken() {
    return widget.errorWidget ??
        const ColoredBox(
          color: Color(0x1F000000),
          child: Center(child: Icon(FluentIcons.photo_error)),
        );
  }

  Widget _networkImage() {
    return Image.network(
      widget.url,
      headers: widget.headers,
      width: widget.width,
      height: widget.height,
      fit: widget.fit,
      cacheWidth: widget.lowQuality ? widget.thumbnailWidth : null,
      filterQuality: widget.lowQuality
          ? FilterQuality.low
          : FilterQuality.medium,
      loadingBuilder: widget.showProgress
          ? (context, child, progress) {
              if (progress == null) return child;
              final value = progress.expectedTotalBytes != null
                  ? progress.cumulativeBytesLoaded /
                        progress.expectedTotalBytes!
                  : null;
              return SizedBox(
                width: widget.width,
                height: widget.height,
                child: ColoredBox(
                  color: Color(0x1F000000),
                  child: Center(
                    child: SizedBox(
                      width: 22,
                      height: 22,
                      child: ProgressRing(
                        strokeWidth: 2,
                        value: value == null ? null : value * 100,
                      ),
                    ),
                  ),
                ),
              );
            }
          : null,
      errorBuilder: (_, __, ___) => _broken(),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.persist) return _networkImage();
    final bytes = _bytes;
    if (bytes != null) {
      return Image.memory(
        bytes,
        width: widget.width,
        height: widget.height,
        fit: widget.fit,
        cacheWidth: widget.lowQuality ? widget.thumbnailWidth : null,
        filterQuality: widget.lowQuality
            ? FilterQuality.low
            : FilterQuality.medium,
        errorBuilder: (_, __, ___) => _broken(),
      );
    }
    if (_loading) return _placeholder();
    if (_failed) return _broken();
    return _placeholder();
  }
}
