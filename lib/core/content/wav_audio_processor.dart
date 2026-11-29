import 'dart:math' as math;
import 'dart:typed_data';

/// Deterministic, offline processing for uncompressed PCM 16-bit WAV files.
/// No AI denoising or speech reconstruction is performed.
class WavAudioProcessor {
  static const maxInputBytes = 30 * 1024 * 1024;

  static WavAudioResult process(
    Uint8List input, {
    double targetPeak = 0.88,
    double gateThreshold = 0.012,
    int fadeMilliseconds = 12,
  }) {
    if (input.length < 44 || input.length > maxInputBytes) {
      throw const FormatException('حجم WAV غير صالح أو يتجاوز 30 ميجابايت');
    }
    if (targetPeak <= 0 ||
        targetPeak > 1 ||
        gateThreshold < 0 ||
        gateThreshold > 0.2) {
      throw const FormatException('إعدادات معالجة غير صالحة');
    }
    final bytes = ByteData.sublistView(input);
    String fourcc(int offset) =>
        String.fromCharCodes(input.sublist(offset, offset + 4));
    if (fourcc(0) != 'RIFF' || fourcc(8) != 'WAVE') {
      throw const FormatException('الملف ليس WAV بصيغة RIFF');
    }
    int? format, channels, sampleRate, bits, dataOffset, dataSize;
    var cursor = 12;
    while (cursor + 8 <= input.length) {
      final size = bytes.getUint32(cursor + 4, Endian.little);
      final end = cursor + 8 + size;
      if (end > input.length) throw const FormatException('ملف WAV غير مكتمل');
      final tag = fourcc(cursor);
      if (tag == 'fmt ') {
        if (size < 16) throw const FormatException('ترويسة WAV غير صالحة');
        format = bytes.getUint16(cursor + 8, Endian.little);
        channels = bytes.getUint16(cursor + 10, Endian.little);
        sampleRate = bytes.getUint32(cursor + 12, Endian.little);
        bits = bytes.getUint16(cursor + 22, Endian.little);
      } else if (tag == 'data') {
        dataOffset = cursor + 8;
        dataSize = size;
      }
      cursor = end + (size.isOdd ? 1 : 0);
    }
    if (format != 1 ||
        bits != 16 ||
        (channels != 1 && channels != 2) ||
        sampleRate == null ||
        sampleRate < 8000 ||
        sampleRate > 192000 ||
        dataOffset == null ||
        dataSize == null ||
        dataSize == 0 ||
        dataSize % (channels! * 2) != 0) {
      throw const FormatException(
          'المدعوم فقط WAV PCM 16-bit أحادي أو ثنائي القناة');
    }
    final count = dataSize ~/ 2;
    var peak = 0.0;
    for (var i = 0; i < count; i++) {
      peak = math.max(peak,
          bytes.getInt16(dataOffset + i * 2, Endian.little).abs() / 32768);
    }
    final gain = peak > 0.000001 ? math.min(8.0, targetPeak / peak) : 1.0;
    final output = Uint8List.fromList(input);
    final out = ByteData.sublistView(output);
    final frames = count ~/ channels;
    final fadeFrames =
        math.min(frames ~/ 2, (sampleRate * fadeMilliseconds / 1000).round());
    var gated = 0;
    for (var frame = 0; frame < frames; frame++) {
      var envelope = 1.0;
      if (fadeFrames > 0) {
        envelope = math.min(1.0,
            math.min(frame / fadeFrames, (frames - 1 - frame) / fadeFrames));
      }
      for (var channel = 0; channel < channels; channel++) {
        final i = frame * channels + channel;
        final position = dataOffset + i * 2;
        final original = bytes.getInt16(position, Endian.little);
        final amplitude = original.abs() / 32768;
        // Soft gate: attenuates low-amplitude samples, not intelligent denoising.
        final gateGain =
            gateThreshold == 0 || amplitude >= gateThreshold ? 1.0 : 0.22;
        if (gateGain < 1) gated++;
        final processed = (original * gain * gateGain * envelope)
            .round()
            .clamp(-32768, 32767);
        out.setInt16(position, processed, Endian.little);
      }
    }
    return WavAudioResult(output, peak, gain, gated, frames / sampleRate);
  }
}

class WavAudioResult {
  const WavAudioResult(this.bytes, this.originalPeak, this.appliedGain,
      this.attenuatedSamples, this.durationSeconds);
  final Uint8List bytes;
  final double originalPeak;
  final double appliedGain;
  final int attenuatedSamples;
  final double durationSeconds;
}
