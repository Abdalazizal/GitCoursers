import 'media_transcript.dart';

/// Deterministic, offline conversion. Does not invent facts or answers.
class LectureLearningBuilder {
  static String transcript(List<TranscriptCue> cues) {
    final errors = MediaTranscript.validate(cues);
    if (errors.isNotEmpty) throw FormatException(errors.join('؛ '));
    if (cues.isEmpty) throw const FormatException('لا توجد مقاطع للتصدير');
    return cues
        .map(
            (c) => '[${MediaTranscript.timestamp(c.startMs)}] ${c.text.trim()}')
        .join('\n\n');
  }

  static String lesson(String title, List<TranscriptCue> cues) =>
      '# ${title.trim()}\n\n## أهداف التعلم\n- حدد المفاهيم الرئيسية بعد مراجعة التفريغ.\n\n'
      '## نص المحاضرة مع التوقيت\n${transcript(cues)}\n\n'
      '## تطبيق عملي\n- اكتب مثالاً عملياً مستنداً إلى المحاضرة.\n\n'
      '## التحقق والمراجعة\n- راجع التفريغ مع الملف الأصلي وصحح الأخطاء قبل النشر.';

  static String reviewQuestion(String title) =>
      'ما أهم الأفكار التي تناولتها محاضرة «${title.trim()}»؟ اذكر أمثلة من النص.';
}
