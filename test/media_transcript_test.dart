import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/media_transcript.dart';

void main() {
  test('SRT timestamps and Arabic text are preserved', () {
    final srt = MediaTranscript.toSrt(
        [const TranscriptCue(1500, 3000, 'مرحباً بالعالم')]);
    expect(srt, contains('00:00:01,500 --> 00:00:03,000'));
    expect(srt, contains('مرحباً بالعالم'));
  });
  test('overlapping captions are rejected', () {
    final cues = [
      const TranscriptCue(0, 2000, 'الأول'),
      const TranscriptCue(1000, 3000, 'الثاني')
    ];
    expect(MediaTranscript.validate(cues), isNotEmpty);
    expect(() => MediaTranscript.toSrt(cues), throwsFormatException);
  });
  test('invalid time input is rejected', () {
    expect(MediaTranscript.parseSeconds('-2'), isNull);
    expect(MediaTranscript.parseSeconds('abc'), isNull);
    expect(MediaTranscript.parseSeconds('1.5'), 1500);
  });
}
