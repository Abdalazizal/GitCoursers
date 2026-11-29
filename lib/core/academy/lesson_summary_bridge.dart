import '../knowledge/knowledge_studio.dart';
import 'lesson_reading.dart';

/// Explicit copy of a paragraph into a learner-owned, editable summary.
/// Preserves a source revision reference; never edits the source lesson.
class LessonSummaryBridge {
  static Map<String, dynamic> draft({
    required Map<String, dynamic> publishedLesson,
    required int paragraph,
    required String id,
    DateTime? now,
  }) {
    final body = LessonReading.paragraphs(publishedLesson);
    if (paragraph < 0 || paragraph >= body.length) {
      throw RangeError('الفقرة المختارة غير متاحة');
    }
    final version = publishedLesson['updatedAt']?.toString() ?? '';
    if (publishedLesson['status'] != 'published' ||
        DateTime.tryParse(version) == null) {
      throw StateError('لا يمكن الاقتباس من درس غير منشور أو بلا نسخة موثقة');
    }
    final quote = body[paragraph].split('\n').map((s) => '> $s').join('\n');
    final title = publishedLesson['title']?.toString() ?? 'درس';
    final summaryTitle = 'ملخص: $title';
    return KnowledgeStudio.create(
        id: id,
        title: summaryTitle.length > 180
            ? summaryTitle.substring(0, 180)
            : summaryTitle,
        markdown: '## مقتطف من الدرس\n\n$quote\n\n## أفكاري وملاحظاتي\n\n',
        folder: 'ملخصات الدروس',
        tags: const ['من درس'],
        sourceRef:
            'academy:${publishedLesson['id']}@$version#paragraph=${paragraph + 1}',
        now: now);
  }

  /// Index active local summaries by their immutable lesson reference.
  /// Archived summaries stay in the Knowledge Studio.
  static List<Map<String, dynamic>> relatedDocuments(
      List<Map<String, dynamic>> documents, String lessonId) {
    return documents.where((document) {
      if (document['archived'] == true) return false;
      final source = document['sourceRef'];
      return source is String &&
          LessonSummaryReference.tryParse(source)?.lessonId == lessonId;
    }).toList()
      ..sort((a, b) =>
          b['updatedAt'].toString().compareTo(a['updatedAt'].toString()));
  }
}

/// Safely interpret only links produced by the local lesson-to-summary bridge.
/// Arbitrary links or learner-written strings do not become trusted citations.
class LessonSummaryReference {
  const LessonSummaryReference(
      {required this.lessonId,
      required this.sourceVersion,
      required this.paragraph});
  final String lessonId;
  final String sourceVersion;
  final int paragraph;

  static LessonSummaryReference? tryParse(String source) {
    final match = RegExp(r'^academy:([^@#]+)@([^#]+)#paragraph=([1-9][0-9]*)$')
        .firstMatch(source);
    if (match == null) return null;
    final version = match.group(2)!;
    final paragraph = int.tryParse(match.group(3)!);
    if (DateTime.tryParse(version) == null ||
        paragraph == null ||
        paragraph > 100000) {
      return null;
    }
    return LessonSummaryReference(
        lessonId: match.group(1)!,
        sourceVersion: version,
        paragraph: paragraph);
  }
}
