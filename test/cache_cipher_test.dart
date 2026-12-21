import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/core/cache_cipher.dart';

void main() {
  test('cache cipher round-trips and rejects tampering/wrong key', () {
    final key = CacheCipher.generateKey();
    final plain = Uint8List.fromList(utf8.encode('{"body":"rahasia"}'));
    final encrypted = CacheCipher.encrypt(key, plain);
    expect(CacheCipher.hasMagic(encrypted), true);
    expect(CacheCipher.decrypt(key, encrypted), plain);
    final wrong = CacheCipher.generateKey();
    expect(CacheCipher.decrypt(wrong, encrypted), null);
    final tampered = Uint8List.fromList(encrypted);
    tampered[tampered.length - 1] ^= 0x01;
    expect(CacheCipher.decrypt(key, tampered), null);
    expect(CacheCipher.decrypt(key, plain), null);
  });
}
