import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_overview.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_study_guide.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_policy_cloud.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_self_check.dart';

LearningHallLesson lesson(String id, String status, {int seconds = 20}) =>
    LearningHallLesson(
        id: id,
        title: id,
        outcome: 'تعلم مهارة',
        status: status,
        blockedBy: const [],
        durationSeconds: seconds,
        readingParagraph: 0,
        readingParagraphs: 0,
        noteCount: 0,
        videoWatchedMs: 0,
        pdfFileCount: 0,
        pdfNoteCount: 0,
        hasAudioHistory: false,
        localAttachmentCount: 0,
        lastVisitAt: '');

void main() {
  test('guided plan takes only unblocked lessons and respects exact seconds',
      () {
    final snapshot = LearningHallSnapshot(
        lessons: [
          lesson('b', 'blocked'),
          lesson('c', 'ready', seconds: 75),
          lesson('a', 'active', seconds: 41),
          lesson('d', 'studied')
        ],
        ready: 1,
        active: 1,
        studied: 1,
        blocked: 1,
        notes: 0,
        outdatedNotes: 0,
        offlinePacks: 0);
    final items = LearningHallStudyGuide.recommend(snapshot, budgetSeconds: 99);
    expect(items.map((e) => e.lessonId), ['a', 'c']);
    expect(items.map((e) => e.seconds), [41, 58]);
    expect(items.fold<int>(0, (n, e) => n + e.seconds), 99);
    expect(() => LearningHallStudyGuide.recommend(snapshot, budgetSeconds: 0),
        throwsFormatException);
  });
  test('personal self-rating is version-bound, bounded and never a grade', () {
    final rows = LearningHallSelfCheck.setRating(
        current: [],
        lessonId: 'lesson_a',
        sourceVersion: '2026-11-22T00:00:00Z',
        confidence: 'needs_review');
    expect(rows.first['confidence'], 'needs_review');
    expect(rows.first.containsKey('grade'), false);
    expect(LearningHallSelfCheck.validate(rows), isEmpty);
    expect(
        () => LearningHallSelfCheck.setRating(
            current: rows,
            lessonId: 'lesson_a',
            sourceVersion: '2026-11-22T00:00:00Z',
            confidence: 'not_a_rating'),
        throwsFormatException);
    expect(LearningHallSelfCheck.validate([...rows, ...rows]), isNotEmpty);
  });
  test(
      'approved controls parser fails closed on extra keys and mismatched types',
      () {
    final valid = {
      'scope': LearningHallPolicyCloud.scope,
      'courseRevision': 0,
      'lessonRevision': 0,
      'settings': {...LearningHallPolicyCloud.defaults}
    };
    expect(LearningHallPolicyCloud.parseEffective(valid), isNotNull);
    expect(LearningHallPolicyCloud.parseEffective({...valid, 'scope': 'fake'}),
        isNull);
    expect(
        LearningHallPolicyCloud.parseEffective({
          ...valid,
          'settings': {...LearningHallPolicyCloud.defaults, 'unexpected': true}
        }),
        isNull);
    expect(
        LearningHallPolicyCloud.parseEffective({
          ...valid,
          'settings': {
            ...LearningHallPolicyCloud.defaults,
            'notesEnabled': 'yes'
          }
        }),
        isNull);
  });
  test('source search only shows published lessons and numbered passages', () {
    final stamp = DateTime.utc(2026, 11, 22);
    Map<String, dynamic> node(String id, String type, String? parent,
            {String body = '', String status = 'published'}) =>
        {
          ...AcademyCurriculum.create(
              id: id,
              type: type,
              parentId: parent,
              title: id,
              body: body,
              now: stamp),
          'status': status
        };
    final nodes = <Map<String, dynamic>>[
      node('f', 'field', null),
      node('d', 'discipline', 'f'),
      node('t', 'track', 'd'),
      node('p', 'program', 't'),
      node('c', 'course', 'p'),
      node('u', 'unit', 'c'),
      node('w', 'week', 'u'),
      node('visible', 'lesson', 'w',
          body: 'الخلايا تتكون من أجزاء.\n\nتركيب الخلايا يساعد على الفهم.'),
      node('hidden', 'lesson', 'w',
          body: 'الخلايا مذكورة هنا', status: 'draft'),
    ];
    final result =
        LearningHallStudyGuide.search(nodes: nodes, query: 'الخلايا');
    expect(result.length, 2);
    expect(result.every((r) => r.lessonId == 'visible'), true);
    expect(result.map((r) => r.paragraph), [1, 2]);
    expect(() => LearningHallStudyGuide.search(nodes: nodes, query: 'a'),
        throwsFormatException);
  });
}
