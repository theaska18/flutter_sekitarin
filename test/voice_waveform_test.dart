import 'package:flutter_test/flutter_test.dart';
import 'package:sekitar_app/ui/common.dart';

void main() {
  test('encodes and decodes a voice waveform', () {
    final samples = List<double>.generate(100, (i) => (i % 10) / 10);
    final encoded = encodeVoiceWaveform(samples, bars: 28);
    expect(encoded.startsWith('wv:'), isTrue);
    final decoded = decodeVoiceWaveform(encoded);
    expect(decoded.length, 28);
    expect(decoded.every((v) => v >= 1 && v <= 9), isTrue);
  });

  test('empty samples and plain text bodies decode safely', () {
    expect(encodeVoiceWaveform(const []), '');
    expect(decodeVoiceWaveform(''), isEmpty);
    expect(decodeVoiceWaveform('halo'), isEmpty);
    expect(decodeVoiceWaveform('wv:abc'), isEmpty);
    expect(decodeVoiceWaveform('wv:1,2'), isEmpty);
  });

  test('loudness is preserved in the peak bars', () {
    final samples = List<double>.filled(10, 0.1);
    samples[5] = 1.0;
    final decoded = decodeVoiceWaveform(encodeVoiceWaveform(samples, bars: 10));
    expect(decoded.reduce((a, b) => a > b ? a : b), 9);
  });
}
