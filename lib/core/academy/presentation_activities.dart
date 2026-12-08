import '../assessments/objective_quiz.dart';
import '../assessments/question_governance.dart';

/// Activities inside a lesson presentation (section_03_item_04).
///
/// A slide may carry one activity: a published bank question tagged with a
/// skill that is linked to the lesson as a prerequisite or as its outcome.
/// Viewing a slide and answering its activity are recorded separately, per
/// lesson version. Neither changes lesson progress or skill evidence: the
/// records live under their own key and are never graded as an objective
/// attempt.
abstract final class PresentationActivities {
  static const key = 'lesson_presentation_activity_v1';
  static const maxRecords = 400;

  /// Skills linked to [lessonId] in either direction.
  static Set<String> linkedSkills(String lessonId,
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links) {
    final skills = {
      for (final n in nodes)
        if (n['type'] == 'skill' && n['archived'] != true) n['id'].toString()
    };
    return {
      for (final l in links)
        if (l['beforeId'] == lessonId && skills.contains(l['afterId']))
          l['afterId'] as String
        else if (l['afterId'] == lessonId && skills.contains(l['beforeId']))
          l['beforeId'] as String
    };
  }

  /// Slide index → question, at most one activity per slide, in a stable
  /// order (question id). Only valid, published questions are used.
  static Map<int, Map<String, dynamic>> forSlides(
      {required String lessonId,
      required int slideCount,
      required List<Map<String, dynamic>> nodes,
      required List<Map<String, dynamic>> links,
      required List<Map<String, dynamic>> bank}) {
    if (slideCount < 1) return const {};
    final skills = linkedSkills(lessonId, nodes, links);
    final questions = [
      for (final q in bank)
        if (ObjectiveQuiz.validate(q) == null &&
            QuestionGovernance.isPublished(q) &&
            skills.contains(q['skillId']))
          q
    ]..sort((a, b) => a['id'].toString().compareTo(b['id'].toString()));
    return {
      for (var i = 0; i < questions.length && i < slideCount; i++)
        i: questions[i]
    };
  }

  static String recordId(String lessonId, Object? lessonVersion) =>
      '$lessonId@$lessonVersion';

  /// The record for this lesson version, or a fresh empty one.
  static Map<String, dynamic> recordFor(List<Map<String, dynamic>> records,
      Map<String, dynamic> lesson, int slideCount) {
    final id = recordId(lesson['id'].toString(), lesson['updatedAt']);
    final found = records.where((r) => r['id'] == id).firstOrNull;
    return found == null
        ? {
            'id': id,
            'lessonId': lesson['id'].toString(),
            'lessonVersion': lesson['updatedAt']?.toString() ?? '',
            'slides': slideCount,
            'viewed': <int>[],
            'results': <Map<String, dynamic>>[],
          }
        : Map<String, dynamic>.from(found);
  }

  /// Marks a slide as viewed. Results are untouched.
  static Map<String, dynamic> markViewed(Map<String, dynamic> record, int slide,
      {required DateTime at}) {
    final count = record['slides'] as int;
    if (slide < 0 || slide >= count) throw RangeError('مؤشر الشريحة غير صالح');
    final viewed = {...(record['viewed'] as List).cast<int>(), slide}.toList()
      ..sort();
    return {
      ...record,
      'viewed': viewed,
      'updatedAt': at.toUtc().toIso8601String(),
    };
  }

  /// Records the learner's answer to the activity on [slide]. One result per
  /// question and lesson version: the first answer is the result.
  static Map<String, dynamic> answer(Map<String, dynamic> record,
      {required int slide,
      required Map<String, dynamic> question,
      required int chosen,
      required DateTime at}) {
    final count = record['slides'] as int;
    if (slide < 0 || slide >= count) throw RangeError('مؤشر الشريحة غير صالح');
    if (chosen < 0 || chosen > 3) {
      throw const FormatException('اختر إجابة من الخيارات');
    }
    final results = [
      for (final r in (record['results'] as List))
        Map<String, dynamic>.from(r as Map)
    ];
    if (results.any((r) => r['questionId'] == question['id'])) {
      throw StateError('أجبت عن هذا النشاط؛ النتيجة الأولى هي المسجلة');
    }
    results.add({
      'questionId': question['id'],
      'questionVersion': question['updatedAt'],
      'slide': slide,
      'chosen': chosen,
      'correct': chosen == question['correctIndex'],
      'at': at.toUtc().toIso8601String(),
    });
    return {
      ...record,
      'results': results,
      'updatedAt': at.toUtc().toIso8601String(),
    };
  }

  static Map<String, dynamic>? resultFor(
          Map<String, dynamic> record, Object? questionId) =>
      (record['results'] as List)
          .cast<Map>()
          .where((r) => r['questionId'] == questionId)
          .map((r) => Map<String, dynamic>.from(r))
          .firstOrNull;

  /// Two separate lines: what was viewed, and how the activities went.
  static ({String viewing, String activities}) summary(
      Map<String, dynamic> record,
      {required int activityCount}) {
    final viewed = (record['viewed'] as List).length;
    final results = (record['results'] as List).cast<Map>();
    final correct = results.where((r) => r['correct'] == true).length;
    return (
      viewing: 'المشاهدة: $viewed من ${record['slides']} شريحة',
      activities: activityCount == 0
          ? 'لا توجد أنشطة مرتبطة بمهارات هذا الدرس'
          : 'الأنشطة: أُجيب عن ${results.length} من $activityCount، الصحيح منها $correct',
    );
  }

  /// Replaces or adds [record], keeping at most [maxRecords] newest rows.
  static List<Map<String, dynamic>> save(
      List<Map<String, dynamic>> records, Map<String, dynamic> record) {
    final next = [
      for (final r in records)
        if (r['id'] != record['id']) r,
      record,
    ];
    return next.length > maxRecords
        ? next.sublist(next.length - maxRecords)
        : next;
  }
}
