import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_learning_analytics.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    AcademyCurriculum.create(id: 'field', type: 'field', title: 'العلوم'),
    AcademyCurriculum.create(
        id: 'spec', type: 'discipline', title: 'فيزياء', parentId: 'field'),
    AcademyCurriculum.create(
        id: 'track', type: 'track', title: 'مسار', parentId: 'spec'),
    AcademyCurriculum.create(
        id: 'program', type: 'program', title: 'برنامج', parentId: 'track'),
    AcademyCurriculum.create(
        id: 'course', type: 'course', title: 'دورة', parentId: 'program'),
    AcademyCurriculum.create(
        id: 'unit', type: 'unit', title: 'وحدة', parentId: 'course'),
    AcademyCurriculum.create(
        id: 'lesson1', type: 'lesson', title: 'درس 1', parentId: 'unit'),
    AcademyCurriculum.create(
        id: 'lesson2', type: 'lesson', title: 'درس 2', parentId: 'unit'),
    AcademyCurriculum.create(
        id: 'lesson3', type: 'lesson', title: 'درس 3', parentId: 'unit'),
  ];
  test(
      'counts actual local transition events through field and specialization lineage',
      () {
    final progress = <Map<String, dynamic>>[
      {
        'id': 'lesson1',
        'status': 2,
        'transitions': [
          {'from': 0, 'to': 1, 'at': '2026-11-18T08:00:00Z'},
          {'from': 1, 'to': 2, 'at': '2026-11-18T09:00:00Z'},
        ]
      },
      {
        'id': 'lesson2',
        'status': 1,
        'transitions': [
          {'from': 0, 'to': 1, 'at': '2026-11-19T10:00:00Z'},
        ]
      },
      // A legacy completion remains visible but is NOT invented as an event.
      {'id': 'lesson3', 'status': 2},
      // An orphan progress record is never attributed to this specialization.
      {'id': 'removed_lesson', 'status': 2},
    ];
    final field = AcademyLearningAnalytics.fieldRows(nodes, progress).single;
    final specialization =
        AcademyLearningAnalytics.specializationRows(nodes, progress).single;
    for (final row in [field, specialization]) {
      expect(row['lessons'], 3);
      expect(row['started'], 1);
      expect(row['completed'], 2);
      expect(row['activityEvents'], 3);
      expect(row['completionEvents'], 1);
      expect(row['legacyCompletions'], 1);
      expect(row['latestActivityAt'], '2026-11-19T10:00:00.000Z');
    }
  });

  test('empty real activity remains zero despite having curriculum content',
      () {
    final result =
        AcademyLearningAnalytics.specializationRows(nodes, const []).single;
    expect(result['lessons'], 3);
    expect(result['activityEvents'], 0);
    expect(result['completed'], 0);
  });

  test(
      'malformed learning history is rejected instead of producing misleading metrics',
      () {
    expect(
        () => AcademyLearningAnalytics.fieldRows(nodes, [
              {
                'id': 'lesson1',
                'status': 2,
                'transitions': [
                  {'from': 0, 'to': 1, 'at': '2026-11-19T10:00:00Z'},
                ]
              },
            ]),
        throwsFormatException);
  });
}
