import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/l10n/ui_text.dart';
import 'package:sekitar_app/ui/common.dart';

void main() {
  setUp(() {
    UiText.languageCode = 'id';
  });

  test('preview handles basic message types', () {
    expect(messagePreview({'type': 'text', 'body': 'halo'}), 'halo');
    expect(messagePreview({'type': 'image'}), contains('Foto'));
    expect(messagePreview({'type': 'audio'}), contains('Pesan suara'));
    expect(messagePreview({'type': 'location'}), contains('Lokasi'));
    expect(
      messagePreview({'type': 'poll', 'poll': {'question': 'Makan apa?'}}),
      'Makan apa?',
    );
    expect(messagePreviewIcon({'type': 'audio'}), isNotNull);
    expect(messagePreviewIcon({'type': 'poll'}), isNotNull);
    expect(messagePreviewIcon({'type': 'text', 'body': 'x'}), isNull);
  });

  test('deleted and empty messages use safe fallbacks', () {
    expect(messagePreview(null), isNotEmpty);
    expect(
      messagePreview({'type': 'text', 'body': 'x', 'deleted_at': '2026-01-01'}),
      isNotEmpty,
    );
  });

  test('audio voice notes never expose the internal waveform payload', () {
    final preview = messagePreview({
      'type': 'audio',
      'body': 'wv:1,4,9,3,5,7,2,8,6,1,4,9,3,5,7,2,8,6,1,4,9,3,5,7,2,8,6,1',
    });
    expect(preview, isNot(contains('wv:')));
    expect(preview, contains('Pesan suara'));
  });
}
