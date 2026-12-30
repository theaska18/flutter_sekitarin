import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// A GIF picked by the user and kept on this device (no server upload until
/// the GIF is actually sent in a chat).
class LocalGif {
  const LocalGif({
    required this.id,
    required this.name,
    this.path,
    this.bytesBase64,
  });

  final String id;
  final String name;
  final String? path;
  final String? bytesBase64;

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        if (path != null) 'path': path,
        if (bytesBase64 != null) 'bytes': bytesBase64,
      };

  static LocalGif? fromJson(dynamic raw) {
    if (raw is! Map) return null;
    final id = '${raw['id'] ?? ''}'.trim();
    final name = '${raw['name'] ?? 'gif.gif'}'.trim();
    if (id.isEmpty) return null;
    final path = raw['path'] is String ? raw['path'] as String : null;
    final bytes = raw['bytes'] is String ? raw['bytes'] as String : null;
    if (path == null && bytes == null) return null;
    if (path != null && !kIsWeb && !File(path).existsSync()) return null;
    return LocalGif(
      id: id,
      name: name.isEmpty ? 'gif.gif' : name,
      path: path,
      bytesBase64: bytes,
    );
  }
}

/// Device-local custom GIF library: files live under app support and the
/// ordered list is stored in SharedPreferences.
class CustomGifStore {
  static const String _prefKey = 'sekitar_custom_gifs_v1';

  static Future<List<LocalGif>> load() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_prefKey);
    if (raw == null || raw.trim().isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      final out = <LocalGif>[];
      for (final row in decoded) {
        final gif = LocalGif.fromJson(row);
        if (gif != null) out.add(gif);
      }
      return out;
    } catch (_) {
      return [];
    }
  }

  static Future<void> _save(List<LocalGif> items) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _prefKey,
      jsonEncode(items.map((item) => item.toJson()).toList()),
    );
  }

  static Future<LocalGif> add({
    String? sourcePath,
    Uint8List? bytes,
    required String name,
  }) async {
    final safeName = name.toLowerCase().endsWith('.gif') ? name : '$name.gif';
    final id = DateTime.now().microsecondsSinceEpoch.toString();
    if (kIsWeb) {
      if (bytes == null || bytes.isEmpty) {
        throw const FormatException('missing bytes');
      }
      final item = LocalGif(
        id: id,
        name: safeName,
        bytesBase64: base64Encode(bytes),
      );
      final items = await load();
      items.insert(0, item);
      await _save(items);
      return item;
    }
    final dir = Directory('${(await getApplicationSupportDirectory()).path}/custom_gifs');
    await dir.create(recursive: true);
    final destination = File('${dir.path}/$id.gif');
    if (sourcePath != null) {
      await File(sourcePath).copy(destination.path);
    } else if (bytes != null) {
      await destination.writeAsBytes(bytes, flush: true);
    } else {
      throw const FormatException('missing source');
    }
    final item = LocalGif(id: id, name: safeName, path: destination.path);
    final items = await load();
    items.insert(0, item);
    await _save(items);
    return item;
  }

  static Future<void> remove(LocalGif gif) async {
    final items = await load();
    items.removeWhere((item) => item.id == gif.id);
    await _save(items);
    if (!kIsWeb && gif.path != null) {
      try {
        final file = File(gif.path!);
        if (await file.exists()) await file.delete();
      } catch (_) {}
    }
  }
}
