import 'dart:convert';
import 'dart:math';
import 'dart:typed_data';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:pointycastle/export.dart';

import '../core/cache_cipher.dart';

/// End-to-end text encryption for opt-in "secret chat" conversations.
///
/// A key is derived locally from a passphrase both participants share
/// out-of-band (PBKDF2-HMAC-SHA256). Only the AES-GCM ciphertext is sent to
/// and stored by the server (`e2ee:v1:` prefix); the passphrase never leaves
/// the device. Text messages, stickers and captions are encrypted; media,
/// locations and order cards are not covered by this mode.
class E2eeService {
  E2eeService._();

  static const prefix = 'e2ee:v1:';
  static const mediaPrefix = 'e2ee-media:v1:';
  static const _iterations = 12000;
  static const _storagePrefix = 'sekitar_e2ee_v1_';
  static const _recoveryStoragePrefix = 'sekitar_e2ee_recovery_v1_';
  static const _secure = FlutterSecureStorage();
  static final Map<int, Uint8List> _keys = {};

  static bool isEncrypted(String? body) =>
      body != null && body.startsWith(prefix);

  /// Visible preview for chat lists / reply quotes without exposing secrets.
  static String previewPlaceholder() => '[Pesan terenkripsi]';

  static Uint8List _derive(String saltText, String secret) {
    final salt = utf8.encode(saltText);
    final derivator = PBKDF2KeyDerivator(HMac(SHA256Digest(), 64))
      ..init(Pbkdf2Parameters(Uint8List.fromList(salt), _iterations, 32));
    return derivator.process(Uint8List.fromList(utf8.encode(secret)));
  }

  static Uint8List deriveKey(int conversationId, String passphrase) {
    return _derive('sekitar-e2ee-v1-$conversationId', passphrase);
  }

  /// Short verification fingerprint both participants can compare.
  static String fingerprint(int conversationId) {
    final key = _keys[conversationId];
    if (key == null) return '';
    final digest = SHA256Digest().process(key);
    final bytes = digest.sublist(0, 8);
    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join()
        .toUpperCase();
    return '${hex.substring(0, 4)} ${hex.substring(4, 8)} '
        '${hex.substring(8, 12)} ${hex.substring(12, 16)}';
  }

  /// Generates (or reuses the device's saved) recovery code and an encrypted
  /// key envelope safe to upload for multi-device restore.
  static Future<E2eeRecovery?> createRecovery(int conversationId) async {
    final key = _keys[conversationId];
    if (key == null || key.length != 32) return null;
    String? code;
    try {
      code = await _secure.read(key: '$_recoveryStoragePrefix$conversationId');
    } catch (_) {}
    if (code == null || code.trim().isEmpty) {
      final rng = Random.secure();
      final raw = Uint8List.fromList(
          List<int>.generate(16, (_) => rng.nextInt(256)));
      code = base64UrlEncode(raw).replaceAll('=', '');
      try {
        await _secure.write(
          key: '$_recoveryStoragePrefix$conversationId',
          value: code,
        );
      } catch (_) {}
    }
    final derived = _derive('sekitar-e2ee-recovery-v1-$conversationId', code);
    final envelope = CacheCipher.encrypt(derived, key);
    return E2eeRecovery(code, base64Encode(envelope));
  }

  /// Restores the conversation key from a recovery code + encrypted envelope.
  static Future<bool> restoreFromRecovery(
    int conversationId,
    String recoveryCode,
    String envelope,
  ) async {
    try {
      final code = recoveryCode.trim();
      final derived = _derive('sekitar-e2ee-recovery-v1-$conversationId', code);
      final decrypted = CacheCipher.decrypt(derived, base64Decode(envelope.trim()));
      if (decrypted == null || decrypted.length != 32) return false;
      final key = Uint8List.fromList(decrypted);
      _keys[conversationId] = key;
      try {
        await _secure.write(
          key: '$_storagePrefix$conversationId',
          value: base64Encode(key),
        );
        await _secure.write(
          key: '$_recoveryStoragePrefix$conversationId',
          value: code,
        );
      } catch (_) {}
      return true;
    } catch (_) {
      return false;
    }
  }

  static Future<void> load(int conversationId) async {
    if (_keys.containsKey(conversationId)) return;
    try {
      final stored = await _secure.read(key: '$_storagePrefix$conversationId');
      if (stored == null || stored.isEmpty) return;
      final bytes = base64Decode(stored);
      if (bytes.length == 32) {
        _keys[conversationId] = Uint8List.fromList(bytes);
      }
    } catch (_) {
      // Secure storage unavailable: secret chat stays off.
    }
  }

  static bool isEncryptedMedia(String? body) =>
      body != null && body.startsWith(mediaPrefix);

  static String mediaName(String body) => isEncryptedMedia(body)
      ? body.substring(mediaPrefix.length)
      : body;

  /// Encrypts raw media bytes with the conversation key.
  static Uint8List? encryptBytes(int conversationId, List<int> plain) {
    final key = _keys[conversationId];
    if (key == null || key.length != 32) return null;
    try {
      return CacheCipher.encrypt(key, plain);
    } catch (_) {
      return null;
    }
  }

  /// Decrypts encrypted media bytes; null when key missing or data invalid.
  static Uint8List? decryptBytes(int conversationId, List<int> cipher) {
    final key = _keys[conversationId];
    if (key == null || key.length != 32) return null;
    try {
      return CacheCipher.decrypt(key, cipher);
    } catch (_) {
      return null;
    }
  }

  static bool enabled(int conversationId) => _keys.containsKey(conversationId);

  static Future<void> setPassphrase(
    int conversationId,
    String passphrase,
  ) async {
    final key = deriveKey(conversationId, passphrase);
    _keys[conversationId] = key;
    try {
      await _secure.write(
        key: '$_storagePrefix$conversationId',
        value: base64Encode(key),
      );
    } catch (_) {}
  }

  static Future<void> disable(int conversationId) async {
    _keys.remove(conversationId);
    try {
      await _secure.delete(key: '$_storagePrefix$conversationId');
    } catch (_) {}
  }

  /// Encrypts [plain] for [conversationId]. Returns null when no key is set.
  static String? encrypt(int conversationId, String plain) {
    final key = _keys[conversationId];
    if (key == null) return null;
    final encrypted = CacheCipher.encrypt(key, utf8.encode(plain));
    return '$prefix${base64Encode(encrypted)}';
  }

  /// Decrypts an `e2ee:v1:` body synchronously using the loaded device key.
  /// Returns null when the key is missing or authentication fails.
  static String? decryptSync(int conversationId, String body) {
    if (!isEncrypted(body)) return body;
    final key = _keys[conversationId];
    if (key == null) return null;
    try {
      final raw = base64Decode(body.substring(prefix.length));
      final plain = CacheCipher.decrypt(key, raw);
      if (plain == null) return null;
      return utf8.decode(plain);
    } catch (_) {
      return null;
    }
  }
}

/// Recovery code + server-safe encrypted key envelope.
class E2eeRecovery {
  const E2eeRecovery(this.code, this.envelope);

  final String code;
  final String envelope;
}
