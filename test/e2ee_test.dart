import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/core/cache_cipher.dart';
import 'package:sekitar_app/services/e2ee_service.dart';

void main() {
  test('secret chat key derivation is deterministic and scoped', () {
    final a = E2eeService.deriveKey(7, 'rahasia123');
    final b = E2eeService.deriveKey(7, 'rahasia123');
    final c = E2eeService.deriveKey(8, 'rahasia123');
    final d = E2eeService.deriveKey(7, 'rahasia124');
    expect(a, equals(b));
    expect(a, isNot(equals(c)));
    expect(a, isNot(equals(d)));
    expect(a.length, 32);
  });

  test('e2ee envelope round-trips with AES-GCM and rejects wrong key', () {
    final key = E2eeService.deriveKey(1, 'kode-rahasia');
    final plain = 'Halo, ini pesan rahasia 🔐';
    final envelope = '${E2eeService.prefix}${base64Encode(CacheCipher.encrypt(key, utf8.encode(plain)))}';
    expect(E2eeService.isEncrypted(envelope), isTrue);
    final raw = base64Decode(envelope.substring(E2eeService.prefix.length));
    final decrypted = CacheCipher.decrypt(key, raw);
    expect(utf8.decode(decrypted!), plain);
    final wrong = E2eeService.deriveKey(1, 'salah');
    expect(CacheCipher.decrypt(wrong, raw), isNull);
  });
}
