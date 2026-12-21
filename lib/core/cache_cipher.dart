import 'dart:math';
import 'dart:typed_data';

import 'package:pointycastle/export.dart';

/// Small AES-256-GCM helper for encrypting local app caches at rest.
///
/// Wire format: `SKC1` magic (4 bytes) + 12-byte nonce + ciphertext + 16-byte
/// authentication tag. The key lives in platform secure storage (Keychain /
/// Android Keystore via flutter_secure_storage).
class CacheCipher {
  const CacheCipher._();

  static const int keyLength = 32;
  static const int nonceLength = 12;
  static const int tagBits = 128;
  static const List<int> magic = [0x53, 0x4B, 0x43, 0x31]; // SKC1

  static bool hasMagic(List<int> data) {
    if (data.length < magic.length) return false;
    for (var i = 0; i < magic.length; i++) {
      if (data[i] != magic[i]) return false;
    }
    return true;
  }

  static Uint8List generateKey() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(keyLength, (_) => random.nextInt(256)),
    );
  }

  static Uint8List _randomNonce() {
    final random = Random.secure();
    return Uint8List.fromList(
      List<int>.generate(nonceLength, (_) => random.nextInt(256)),
    );
  }

  static Uint8List encrypt(Uint8List key, List<int> plaintext) {
    if (key.length != keyLength) {
      throw ArgumentError('Cache key must be 32 bytes');
    }
    final nonce = _randomNonce();
    final cipher = GCMBlockCipher(AESEngine())
      ..init(
        true,
        AEADParameters(KeyParameter(key), tagBits, nonce, Uint8List(0)),
      );
    final encrypted = cipher.process(Uint8List.fromList(plaintext));
    final out = Uint8List(magic.length + nonce.length + encrypted.length);
    out.setRange(0, magic.length, magic);
    out.setRange(magic.length, magic.length + nonce.length, nonce);
    out.setRange(magic.length + nonce.length, out.length, encrypted);
    return out;
  }

  /// Returns null when the format is invalid, the key is wrong, or the
  /// ciphertext/tag was tampered with.
  static Uint8List? decrypt(Uint8List key, List<int> data) {
    if (key.length != keyLength || !hasMagic(data)) return null;
    final header = magic.length + nonceLength;
    const tagBytes = tagBits ~/ 8;
    if (data.length < header + tagBytes) return null;
    try {
      final nonce = Uint8List.fromList(
        data.sublist(magic.length, magic.length + nonceLength),
      );
      final ciphertext = Uint8List.fromList(data.sublist(header));
      final cipher = GCMBlockCipher(AESEngine())
        ..init(
          false,
          AEADParameters(KeyParameter(key), tagBits, nonce, Uint8List(0)),
        );
      return cipher.process(ciphertext);
    } catch (_) {
      return null;
    }
  }
}
