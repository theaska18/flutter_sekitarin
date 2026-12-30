import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:path_provider/path_provider.dart';

import '../core/cache_cipher.dart';

/// Disk-backed message cache so opening a conversation paints instantly, even
/// after the app process was restarted (like a messenger app).
class ChatCache {
  static const int _maxMessages = 200;
  static const String _keyStorageName = 'sekitar_chat_cache_key_v1';

  static final Map<int, List<Map<String, dynamic>>> _messages = {};
  static final Map<int, int> _lastIds = {};
  static final Set<int> _present = {};
  static final Map<int, Timer> _writeTimers = {};

  static Directory? _dir;
  static Uint8List? _key;

  static Future<void> init() async {
    if (kIsWeb) return;
    try {
      final base = await getApplicationSupportDirectory();
      final dir = Directory('${base.path}/chat_cache');
      if (!dir.existsSync()) dir.createSync(recursive: true);
      _dir = dir;
    } catch (_) {
      // Disk cache is best-effort; the API still loads messages.
    }
    try {
      const storage = FlutterSecureStorage();
      final existing = await storage.read(key: _keyStorageName);
      if (existing != null && existing.isNotEmpty) {
        final decoded = base64.decode(existing);
        if (decoded.length == CacheCipher.keyLength) {
          _key = Uint8List.fromList(decoded);
        }
      }
      if (_key == null) {
        final created = CacheCipher.generateKey();
        await storage.write(
          key: _keyStorageName,
          value: base64.encode(created),
        );
        _key = created;
      }
    } catch (_) {
      // No secure key available: keep chat cache in memory only and never
      // write plaintext message bodies to disk.
      _key = null;
    }
  }

  static File? _file(int conversationId) {
    final dir = _dir;
    if (dir == null) return null;
    return File('${dir.path}/$conversationId.json');
  }

  /// Loads a conversation from disk into memory. Synchronous so the first
  /// frame of the chat room can already show the cached messages.
  static void hydrate(int conversationId) {
    if (_present.contains(conversationId)) return;
    final file = _file(conversationId);
    if (file == null || !file.existsSync()) return;
    try {
      final raw = file.readAsBytesSync();
      dynamic decoded;
      var migratedPlaintext = false;
      if (CacheCipher.hasMagic(raw)) {
        final key = _key;
        if (key == null) return;
        final plain = CacheCipher.decrypt(key, raw);
        if (plain == null) {
          // Corrupt or tampered cache: drop it; the API reloads from server.
          try {
            file.deleteSync();
          } catch (_) {}
          return;
        }
        decoded = jsonDecode(utf8.decode(plain));
      } else {
        // Legacy plaintext cache from an older app version: migrate it to
        // encrypted storage immediately (or erase it when no key exists).
        decoded = jsonDecode(utf8.decode(raw));
        migratedPlaintext = true;
      }
      if (decoded is! List) return;
      final messages = decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      _messages[conversationId] = messages;
      _lastIds[conversationId] = messages.fold<int>(
        0,
        (value, item) => math.max(value, (item['message_id'] as int?) ?? 0),
      );
      _present.add(conversationId);
      if (migratedPlaintext) {
        if (_key != null) {
          unawaited(_writeEncryptedAsync(file, messages));
        } else {
          try {
            file.deleteSync();
          } catch (_) {}
        }
      }
    } catch (_) {
      // Corrupt cache: ignore and let the API fill it.
    }
  }

  /// Background version of [hydrate]: decrypts and parses the cache file in a
  /// worker isolate so opening a chat never blocks the UI thread.
  static Future<void> hydrateAsync(int conversationId) async {
    if (kIsWeb || _present.contains(conversationId)) return;
    final file = _file(conversationId);
    if (file == null || !file.existsSync()) return;
    final key = _key;
    try {
      final result = await Isolate.run(
        () => _decodeCacheFile(file.path, key),
      );
      if (result == null) {
        try {
          file.deleteSync();
        } catch (_) {}
        return;
      }
      final messages = (result['messages'] as List)
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      _messages[conversationId] = messages;
      _lastIds[conversationId] = messages.fold<int>(
        0,
        (value, item) => math.max(value, (item['message_id'] as int?) ?? 0),
      );
      _present.add(conversationId);
      if (result['migrated'] == true && key != null) {
        unawaited(_writeEncryptedAsync(file, messages));
      }
    } catch (_) {
      // Corrupt cache: ignore and let the API fill it.
    }
  }

  static bool has(int conversationId) => _present.contains(conversationId);

  static List<Map<String, dynamic>> messages(int conversationId) {
    return (_messages[conversationId] ?? const [])
        .map((item) => Map<String, dynamic>.from(item))
        .toList();
  }

  static int lastId(int conversationId) => _lastIds[conversationId] ?? 0;

  static void save(int conversationId, List<Map<String, dynamic>> messages) {
    final trimmed = messages.length > _maxMessages
        ? messages.sublist(messages.length - _maxMessages)
        : messages;
    _messages[conversationId] =
        trimmed.map((item) => Map<String, dynamic>.from(item)).toList();
    _lastIds[conversationId] = trimmed.fold<int>(
      0,
      (value, item) => math.max(value, (item['message_id'] as int?) ?? 0),
    );
    _present.add(conversationId);
    _persist(conversationId);
  }

  static void upsert(int conversationId, Map<String, dynamic> message) {
    final id = message['message_id'];
    if (id is! int) return;
    final list = _messages.putIfAbsent(conversationId, () => []);
    final index = list.indexWhere((item) => item['message_id'] == id);
    if (index >= 0) {
      list[index] = Map<String, dynamic>.from(message);
    } else {
      list.add(Map<String, dynamic>.from(message));
      list.sort(
          (a, b) => (a['message_id'] as int).compareTo(b['message_id'] as int));
      if (list.length > _maxMessages) {
        list.removeRange(0, list.length - _maxMessages);
      }
    }
    _lastIds[conversationId] = math.max(_lastIds[conversationId] ?? 0, id);
    _present.add(conversationId);
    _persist(conversationId);
  }

  static void removeMessage(int conversationId, int messageId) {
    final list = _messages[conversationId];
    if (list == null) return;
    list.removeWhere((item) => item['message_id'] == messageId);
    // Recompute the newest cached id: leaving the deleted id behind made the
    // chat room load/poll from a message that no longer exists for this user.
    _lastIds[conversationId] = list.fold<int>(
      0,
      (value, item) => math.max(value, (item['message_id'] as int?) ?? 0),
    );
    _persist(conversationId);
  }

  static void markDeleted(int conversationId, Map<String, dynamic> message) {
    final id = message['message_id'];
    if (id is! int) return;
    final list = _messages[conversationId];
    if (list == null) return;
    final index = list.indexWhere((item) => item['message_id'] == id);
    if (index < 0) return;
    list[index]['deleted_at'] = message['deleted_at'];
    list[index]['body'] = null;
    list[index]['media_id'] = null;
    _persist(conversationId);
  }

  static Future<void> _writeEncryptedAsync(
    File file,
    List<Map<String, dynamic>> messages,
  ) async {
    final key = _key;
    if (key == null) return;
    try {
      final plain = Uint8List.fromList(utf8.encode(jsonEncode(messages)));
      final encrypted = await Isolate.run(
        () => CacheCipher.encrypt(key, plain),
      );
      await file.writeAsBytes(encrypted, flush: true);
    } catch (_) {
      // Ignore disk errors; the in-memory cache still works.
    }
  }

  /// Debounced so a burst of incoming messages does not block the UI thread.
  static void _persist(int conversationId) {
    if (_dir == null || _key == null) return;
    _writeTimers[conversationId]?.cancel();
    _writeTimers[conversationId] = Timer(const Duration(milliseconds: 400), () {
      _writeTimers.remove(conversationId);
      final file = _file(conversationId);
      if (file == null) return;
      final snapshot = (_messages[conversationId] ?? const [])
          .map((item) => Map<String, dynamic>.from(item))
          .toList();
      unawaited(_writeEncryptedAsync(file, snapshot));
    });
  }

  static void clear(int conversationId) {
    _writeTimers.remove(conversationId)?.cancel();
    _messages.remove(conversationId);
    _lastIds.remove(conversationId);
    _present.remove(conversationId);
    try {
      final file = _file(conversationId);
      if (file != null && file.existsSync()) file.deleteSync();
    } catch (_) {}
  }

  static void clearAll() {
    for (final timer in _writeTimers.values) {
      timer.cancel();
    }
    _writeTimers.clear();
    _messages.clear();
    _lastIds.clear();
    _present.clear();
    final dir = _dir;
    if (dir == null) return;
    try {
      for (final entity in dir.listSync()) {
        if (entity is File && entity.path.endsWith('.json')) {
          entity.deleteSync();
        }
      }
    } catch (_) {}
  }
}

/// Draft text per conversation so leaving a chat shows "Draft: …" in the
/// conversation list (like a messenger app).
class ChatDrafts {
  static final Map<int, String> _drafts = {};

  /// Bumped whenever a draft changes so the chat list can rebuild.
  static final ValueNotifier<int> revision = ValueNotifier<int>(0);

  static String? text(int conversationId) {
    final draft = _drafts[conversationId];
    return draft == null || draft.trim().isEmpty ? null : draft;
  }

  static void set(int conversationId, String? text) {
    final value = text ?? '';
    final existing = _drafts[conversationId];
    if (existing == value) return;
    if (value.trim().isEmpty) {
      _drafts.remove(conversationId);
    } else {
      _drafts[conversationId] = value;
    }
    revision.value++;
  }

  static void clear(int conversationId) {
    if (_drafts.remove(conversationId) != null) revision.value++;
  }

  static void clearAll() {
    if (_drafts.isEmpty) return;
    _drafts.clear();
    revision.value++;
  }
}


Map<String, dynamic>? _decodeCacheFile(String path, Uint8List? key) {
  try {
    final raw = File(path).readAsBytesSync();
    dynamic decoded;
    var migrated = false;
    if (CacheCipher.hasMagic(raw)) {
      if (key == null) return null;
      final plain = CacheCipher.decrypt(key, raw);
      if (plain == null) return null;
      decoded = jsonDecode(utf8.decode(plain));
    } else {
      decoded = jsonDecode(utf8.decode(raw));
      migrated = true;
    }
    if (decoded is! List) return null;
    return {
      'messages': decoded
          .whereType<Map>()
          .map((item) => Map<String, dynamic>.from(item))
          .toList(),
      'migrated': migrated,
    };
  } catch (_) {
    return null;
  }
}
