import 'academy_curriculum.dart';
import 'learning_hall_overview.dart';
import 'lesson_reading.dart';
import 'curriculum_learning_path.dart';

/// Deterministic, local, explainable study guidance. NOT an LLM or a
/// clinical/educational diagnosis. Never unlocks a server-controlled lesson.
class LearningHallStudyGuide {
  const LearningHallStudyGuide._();

  static List<StudySuggestion> recommend(LearningHallSnapshot snapshot,
      {int budgetSeconds = 3600,
      int limit = 8,
      Map<String, String> selfRatings = const {}}) {
    if (budgetSeconds < 1 || budgetSeconds > 86400 || limit < 1 || limit > 30) {
      throw const FormatException('حد وقت الدراسة أو عدد التوصيات غير صالح');
    }
    final candidates = snapshot.lessons
        .where((item) =>
            item.status == CurriculumLearningPath.ready ||
            item.status == CurriculumLearningPath.active)
        .toList();
    candidates.sort((a, b) {
      int score(LearningHallLesson item) =>
          (selfRatings[item.id] == 'needs_review' ? 200 : 0) +
          (selfRatings[item.id] == 'practicing' ? 60 : 0) +
          (item.status == CurriculumLearningPath.active ? 100 : 0) +
          (item.readingParagraph > 0 ? 20 : 0) +
          (item.noteCount > 0 ? 10 : 0) +
          (item.pdfNoteCount > 0 ? 5 : 0);
      final comparison = score(b).compareTo(score(a));
      return comparison != 0 ? comparison : a.id.compareTo(b.id);
    });
    var remaining = budgetSeconds;
    final results = <StudySuggestion>[];
    for (final item in candidates) {
      if (results.length == limit || remaining == 0) break;
      // Exact seconds; never force a 5-minute minimum or round to minutes.
      final desired = item.durationSeconds > 0 ? item.durationSeconds : 600;
      final planned = desired < remaining ? desired : remaining;
      results.add(StudySuggestion(
        lessonId: item.id,
        title: item.title,
        seconds: planned,
        reason: selfRatings[item.id] == 'needs_review'
            ? 'قيّمت هذا الدرس سابقًا بأنه يحتاج مراجعة؛ القرار شخصي وغير رسمي.'
            : item.status == CurriculumLearningPath.active
                ? 'بدأت هذا الدرس بالفعل؛ استكمل موضعك المحفوظ.'
                : 'الدرس متاح محليًا ولا تظهر له متطلبات ناقصة.',
      ));
      remaining -= planned;
    }
    return List.unmodifiable(results);
  }

  static List<StudyExcerpt> search({
    required List<Map<String, dynamic>> nodes,
    required String query,
    int limit = 12,
  }) {
    if (query.trim().length < 2 ||
        query.length > 180 ||
        limit < 1 ||
        limit > 30) {
      throw const FormatException('اكتب عبارة بحث من حرفين إلى 180 حرفًا');
    }
    final terms =
        normalize(query).split(' ').where((x) => x.length > 1).toSet();
    if (terms.isEmpty) throw const FormatException('لا توجد كلمات صالحة للبحث');
    final matches = <StudyExcerpt>[];
    for (final node in nodes) {
      if (node['type'] != 'lesson' ||
          !AcademyCurriculum.isVisible(node['id'].toString(), nodes)) {
        continue;
      }
      final paragraphs = LessonReading.paragraphs(node);
      for (var index = 0; index < paragraphs.length; index++) {
        final paragraph = paragraphs[index];
        final cleaned = normalize(paragraph);
        final count = terms.where((word) => cleaned.contains(word)).length;
        if (count == 0) continue;
        matches.add(StudyExcerpt(
          lessonId: node['id'].toString(),
          lessonTitle: node['title'].toString(),
          paragraph: index + 1,
          quote: paragraph.length > 320
              ? '${paragraph.substring(0, 320)}…'
              : paragraph,
          matches: count,
        ));
      }
    }
    matches.sort((a, b) {
      final score = b.matches.compareTo(a.matches);
      return score != 0
          ? score
          : '${a.lessonId}_${a.paragraph}'
              .compareTo('${b.lessonId}_${b.paragraph}');
    });
    return List.unmodifiable(matches.take(limit));
  }

  static String normalize(String text) => text
      .toLowerCase()
      .replaceAll(RegExp(r'[\u064B-\u065F\u0670\u0640]'), '')
      .replaceAll(RegExp(r'[أإآ]'), 'ا')
      .replaceAll('ى', 'ي')
      .replaceAll(RegExp(r'[^\u0621-\u064A\w]+'), ' ')
      .replaceAll(RegExp(r'\s+'), ' ')
      .trim();
}

class StudySuggestion {
  const StudySuggestion(
      {required this.lessonId,
      required this.title,
      required this.seconds,
      required this.reason});
  final String lessonId, title, reason;
  final int seconds;
}

class StudyExcerpt {
  const StudyExcerpt(
      {required this.lessonId,
      required this.lessonTitle,
      required this.paragraph,
      required this.quote,
      required this.matches});
  final String lessonId, lessonTitle, quote;
  final int paragraph, matches;
}
