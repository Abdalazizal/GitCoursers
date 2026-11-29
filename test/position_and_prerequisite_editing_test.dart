import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/learning_graph.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'track', 'title': 'مسار', 'level': 2, 'parentId': ''},
    {'id': 'a', 'title': 'أ', 'level': 5, 'parentId': 'track'},
    {'id': 'b', 'title': 'ب', 'level': 5, 'parentId': 'track'},
    {'id': 'c', 'title': 'ج', 'level': 5, 'parentId': 'track'},
  ];

  group('lesson position', () {
    final progress = [
      {
        'id': 'a',
        'status': 1,
        'updatedAt': '2026-11-10T08:00:00.000Z',
        'completedAt': null
      },
      {
        'id': 'b',
        'status': 2,
        'updatedAt': '2026-11-11T08:00:00.000Z',
        'completedAt': '2026-11-11T08:00:00.000Z'
      },
    ];

    test(
        'is saved for a lesson in progress without changing updatedAt or the percentage',
        () {
      final next = LessonProgress.setPosition(progress, 'a', 35);
      expect(next[0]['position'], 35);
      expect(next[0]['updatedAt'], '2026-11-10T08:00:00.000Z');
      final summary = ProgressTracking.summaries(nodes, next).single;
      expect(summary['percent'], 33);
      expect(summary['done'], 1);
    });

    test(
        'is refused for a lesson that is not in progress or for an out-of-range value',
        () {
      expect(() => LessonProgress.setPosition(progress, 'b', 50),
          throwsFormatException);
      expect(() => LessonProgress.setPosition(progress, 'c', 50),
          throwsFormatException);
      expect(() => LessonProgress.setPosition(progress, 'a', 101),
          throwsFormatException);
      expect(() => LessonProgress.setPosition(progress, 'a', -1),
          throwsFormatException);
    });

    test(
        'is kept while the lesson stays in progress and dropped when it is completed',
        () {
      final positioned = LessonProgress.setPosition(progress, 'a', 60);
      final stillActive = LessonProgress.update(positioned, 'a', 1);
      expect(stillActive[0]['position'], 60);
      final completed = LessonProgress.update(positioned, 'a', 2);
      expect(completed[0].containsKey('position'), isFalse);
    });

    test('validate rejects a position outside 0-100', () {
      expect(
          LessonProgress.validate([
            {'id': 'a', 'status': 1, 'position': 150},
          ]),
          isNotEmpty);
      expect(
          LessonProgress.validate([
            {'id': 'a', 'status': 1, 'position': 40},
          ]),
          isEmpty);
    });

    test('inProgress lists only lessons in progress, with their saved position',
        () {
      final rows = ProgressTracking.inProgress(
          nodes, LessonProgress.setPosition(progress, 'a', 70));
      expect(rows.length, 1);
      expect(rows.single['title'], 'أ');
      expect(rows.single['position'], 70);
    });
  });

  group('prerequisite editing', () {
    test('sets prerequisites on a lesson and the lock then applies', () {
      final next = ProgressTracking.setPrerequisites(nodes, 'c', ['a', 'b']);
      expect(
          next.firstWhere((n) => n['id'] == 'c')['prerequisites'], ['a', 'b']);
      expect(LearningGraph.validate(next), isEmpty);
      final locked = ProgressTracking.locked(next, const []);
      expect(locked.map((r) => r['title']).toList(), ['ج']);
      expect(locked.single['requires'], 'أ، ب');
    });

    test('does not mutate the input nodes', () {
      ProgressTracking.setPrerequisites(nodes, 'c', ['a']);
      expect(
          nodes.firstWhere((n) => n['id'] == 'c').containsKey('prerequisites'),
          isFalse);
    });

    test('rejects self reference, unknown lesson, and a cycle', () {
      expect(() => ProgressTracking.setPrerequisites(nodes, 'a', ['a']),
          throwsFormatException);
      expect(() => ProgressTracking.setPrerequisites(nodes, 'a', ['ghost']),
          throwsFormatException);
      expect(() => ProgressTracking.setPrerequisites(nodes, 'track', ['a']),
          throwsFormatException);

      final chained = ProgressTracking.setPrerequisites(nodes, 'b', ['a']);
      expect(() => ProgressTracking.setPrerequisites(chained, 'a', ['b']),
          throwsFormatException);
    });

    test('an empty list clears the prerequisites', () {
      final gated = ProgressTracking.setPrerequisites(nodes, 'c', ['a']);
      final cleared = ProgressTracking.setPrerequisites(gated, 'c', []);
      expect(ProgressTracking.locked(cleared, const []), isEmpty);
    });
  });

  group('graph validation of prerequisites', () {
    test('reports a self reference, a cycle, and a non-list value', () {
      final bad = <Map<String, dynamic>>[
        {
          'id': 'x',
          'title': 'س',
          'level': 5,
          'parentId': '',
          'prerequisites': ['x']
        },
        {
          'id': 'y',
          'title': 'ص',
          'level': 5,
          'parentId': '',
          'prerequisites': ['z']
        },
        {
          'id': 'z',
          'title': 'ع',
          'level': 5,
          'parentId': '',
          'prerequisites': ['y']
        },
        {
          'id': 'w',
          'title': 'غ',
          'level': 5,
          'parentId': '',
          'prerequisites': 'y'
        },
      ];
      final errors = LearningGraph.validate(bad);
      expect(errors.any((e) => e.contains('متطلب ذاتي: x')), isTrue);
      expect(errors.any((e) => e.contains('متطلبات دائرية: y')), isTrue);
      expect(errors.any((e) => e.contains('متطلبات غير صالحة: w')), isTrue);
    });
  });
}
