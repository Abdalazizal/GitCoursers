import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';
import 'package:smart_horizons_academy/core/home/home_doctor.dart';
import 'package:smart_horizons_academy/core/learning/learning_graph.dart';

void main() {
  final now = DateTime.utc(2026, 11, 18);
  final nodes = <Map<String, dynamic>>[
    {'id': 'path-1', 'title': 'مسار البرمجة', 'level': 2},
    {'id': 'course-1', 'title': 'دورة دارت', 'level': 3, 'parentId': 'path-1'},
    {
      'id': 'module-1',
      'title': 'الوحدة الأولى',
      'level': 4,
      'parentId': 'course-1'
    },
    {'id': 'lesson-1', 'title': 'درس', 'level': 5, 'parentId': 'module-1'},
  ];
  Map<String, dynamic> journey() => {
        'id': 'j1',
        'title': 'رحلة',
        'date': '2026-11-18',
        'createdAt': now.toIso8601String(),
        'minutes': 30,
        'durationSeconds': 1800,
        'steps': <Map<String, dynamic>>[],
      };

  test('links and unlinks a course without modifying steps or sources', () {
    final original = [journey()];
    expect(LearningGraph.validate(nodes), isEmpty);
    final linked =
        HomeJourney.linkLearningNode(original, 'j1', 'course-1', nodes);
    expect(linked.single['learningNodeId'], 'course-1');
    expect(original.single.containsKey('learningNodeId'), isFalse);
    expect(HomeJourney.validate(linked), isEmpty);
    final unlinked = HomeJourney.linkLearningNode(linked, 'j1', null, nodes);
    expect(unlinked.single.containsKey('learningNodeId'), isFalse);
  });

  test('rejects unknown and unsupported graph nodes', () {
    expect(
        () => HomeJourney.linkLearningNode([journey()], 'j1', 'absent', nodes),
        throwsFormatException);
    // Paths, courses, units and lessons (levels 2–5) are linkable; a level-1
    // root is not a learning target.
    expect(
        HomeJourney.linkLearningNode([journey()], 'j1', 'lesson-1', nodes)
            .single['learningNodeId'],
        'lesson-1');
    final withRoot = [
      {'id': 'root-1', 'title': 'جذر', 'level': 1},
      ...nodes
    ];
    if (LearningGraph.validate(withRoot).isEmpty) {
      expect(
          () => HomeJourney.linkLearningNode(
              [journey()], 'j1', 'root-1', withRoot),
          throwsFormatException);
    }
    expect(
        () => HomeJourney.linkLearningNode(
            [journey()], 'missing', 'course-1', nodes),
        throwsFormatException);
  });

  test('doctor detects broken journey and lesson checkpoint references', () {
    final broken = {...journey(), 'learningNodeId': 'deleted-course'};
    final results = HomeDoctor.inspect({
      LearningGraph.key: nodes,
      HomeJourney.key: [broken],
      'home_resume_points_v1': [
        {
          'id': 'lesson::gone',
          'kind': 'lesson',
          'contentId': 'gone',
          'title': 'درس مفقود',
          'position': 0,
          'total': 10,
          'updatedAt': now.toIso8601String(),
        }
      ],
    });
    expect(
        results.singleWhere(
            (r) => r['key'] == 'journey_learning_links')['severity'],
        'warning');
    expect(
        results
            .singleWhere((r) => r['key'] == 'resume_lesson_links')['severity'],
        'warning');
    expect(broken['learningNodeId'], 'deleted-course');
  });
}
