import 'dart:typed_data';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/wav_audio_processor.dart';

Uint8List wav(List<int> samples) {
  final output = Uint8List(44 + samples.length * 2);
  final b = ByteData.sublistView(output);
  void tag(int offset, String value) {
    for (var i = 0; i < value.length; i++) {
      output[offset + i] = value.codeUnitAt(i);
    }
  }

  tag(0, 'RIFF');
  b.setUint32(4, output.length - 8, Endian.little);
  tag(8, 'WAVE');
  tag(12, 'fmt ');
  b.setUint32(16, 16, Endian.little);
  b.setUint16(20, 1, Endian.little);
  b.setUint16(22, 1, Endian.little);
  b.setUint32(24, 16000, Endian.little);
  b.setUint32(28, 32000, Endian.little);
  b.setUint16(32, 2, Endian.little);
  b.setUint16(34, 16, Endian.little);
  tag(36, 'data');
  b.setUint32(40, samples.length * 2, Endian.little);
  for (var i = 0; i < samples.length; i++) {
    b.setInt16(44 + i * 2, samples[i], Endian.little);
  }
  return output;
}

void main() {
  test('valid WAV preserves header and normalizes nonzero samples', () {
    final original = wav(List<int>.filled(16000, 4000));
    final result = WavAudioProcessor.process(original, fadeMilliseconds: 0);
    expect(result.bytes.length, original.length);
    expect(result.appliedGain, greaterThan(1));
    expect(ByteData.sublistView(result.bytes).getInt16(44, Endian.little),
        greaterThan(4000));
    expect(ByteData.sublistView(original).getInt16(44, Endian.little), 4000);
  });
  test('rejects malformed input', () {
    expect(
        () => WavAudioProcessor.process(Uint8List(44)), throwsFormatException);
  });
  test('silent WAV remains silent', () {
    final result = WavAudioProcessor.process(wav(List<int>.filled(100, 0)));
    expect(ByteData.sublistView(result.bytes).getInt16(44, Endian.little), 0);
  });
}
