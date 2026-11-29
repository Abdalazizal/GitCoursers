import 'media_transcript.dart';

/// Source-grounded review drafts. Answers are direct quotations, not AI facts.
class LectureReviewItem {
  const LectureReviewItem(
      {required this.question,
      required this.answer,
      required this.startMs,
      required this.endMs});
  final String question;
  final String answer;
  final int startMs;
  final int endMs;
}

class LectureReviewBuilder {
  static List<LectureReviewItem> drafts(List<TranscriptCue> cues,
      {int limit = 30}) {
    final errors = MediaTranscript.validate(cues);
    if (errors.isNotEmpty) throw FormatException(errors.join('؛ '));
    if (cues.isEmpty) throw const FormatException('لا يوجد تفريغ نصي');
    if (limit < 1 || limit > 100) throw const FormatException('حد غير صالح');
    return cues.take(limit).map((cue) {
      final time = MediaTranscript.timestamp(cue.startMs);
      return LectureReviewItem(
          question: 'ما المعلومة المذكورة في المحاضرة عند $time؟',
          answer: cue.text.trim(),
          startMs: cue.startMs,
          endMs: cue.endMs);
    }).toList(growable: false);
  }
}
