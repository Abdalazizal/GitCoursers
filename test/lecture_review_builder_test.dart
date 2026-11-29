import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/lecture_review_builder.dart';
import 'package:smart_horizons_academy/core/content/media_transcript.dart';

void main() {
  test('creates source-grounded review items with timestamps', () {
    final items = LectureReviewBuilder.drafts([
      const TranscriptCue(
          1000, 3000, 'الماء يتجمد عند الصفر في الظروف القياسية.'),
    ]);
    expect(items.single.answer, contains('الماء يتجمد'));
    expect(items.single.startMs, 1000);
    expect(items.single.question, contains('00:00:01'));
  });
  test('rejects empty transcript and overlaps', () {
    expect(() => LectureReviewBuilder.drafts([]), throwsFormatException);
    expect(
        () => LectureReviewBuilder.drafts([
              const TranscriptCue(0, 2000, 'أ'),
              const TranscriptCue(1000, 3000, 'ب')
            ]),
        throwsFormatException);
  });
  test('limits number of generated drafts', () {
    final cues = List.generate(
        35, (i) => TranscriptCue(i * 1000, (i + 1) * 1000, 'مقطع $i'));
    expect(LectureReviewBuilder.drafts(cues).length, 30);
  });
}
