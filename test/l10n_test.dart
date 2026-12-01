import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Guards the localization rule in AGENTS.md: every language must carry the
/// same keys as the English template, with non-empty values. When a language is
/// no longer maintained, delete its ARB (and its entry in LocaleController)
/// instead of leaving missing keys behind.
void main() {
  test('every locale ARB matches the English template', () {
    final directory = Directory('lib/l10n');
    final files = directory
        .listSync()
        .whereType<File>()
        .where((file) => file.path.endsWith('.arb'))
        .toList();
    expect(files.length, greaterThanOrEqualTo(16),
        reason: 'The app ships at least 16 languages');

    final template = jsonDecode(
      File('lib/l10n/app_en.arb').readAsStringSync(),
    ) as Map<String, dynamic>;
    final keys = template.keys
        .where((key) => !key.startsWith('@'))
        .toList()
      ..sort();
    expect(keys, isNotEmpty);

    for (final file in files) {
      final data =
          jsonDecode(file.readAsStringSync()) as Map<String, dynamic>;
      final localeKeys = data.keys
          .where((key) => !key.startsWith('@'))
          .toList()
        ..sort();
      expect(
        localeKeys,
        keys,
        reason: '${file.path} has different keys than app_en.arb',
      );
      for (final key in keys) {
        expect(
          '${data[key]}'.trim(),
          isNotEmpty,
          reason: '${file.path}: $key is empty',
        );
      }
    }
  });
}
