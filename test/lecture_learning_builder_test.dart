import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/lecture_learning_builder.dart';
import 'package:smart_horizons_academy/core/content/media_transcript.dart';

void main() {
  test('lesson retains timestamp and exact spoken content', () {
    final lesson = LectureLearningBuilder.lesson('الطاقة', [
      const TranscriptCue(1000, 3000, 'الطاقة الشمسية مصدر متجدد.'),
    ]);
    expect(lesson, contains('الطاقة الشمسية مصدر متجدد.'));
    expect(lesson, contains('00:00:01,000'));
    expect(lesson, contains('راجع التفريغ'));
  });
  test('rejects overlapping transcript cues', () {
    expect(
        () => LectureLearningBuilder.transcript([
              const TranscriptCue(0, 2000, 'الأول'),
              const TranscriptCue(1000, 3000, 'الثاني'),
            ]),
        throwsFormatException);
  });
  test('rejects empty transcript', () {
    expect(() => LectureLearningBuilder.transcript([]), throwsFormatException);
  });
}
