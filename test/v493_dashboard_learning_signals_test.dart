import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_recommendations.dart';

void main() {
  final now = DateTime(2026, 11, 19, 9);
  test(
      'weak practice subjects and unfinished lessons generate explainable actions',
      () {
    final results = StudentDashboardRecommendations.build(
      tasks: [],
      goals: [
        {'archived': false}
      ],
      journeys: [],
      sessions: [],
      integrity: {},
      now: now,
      limit: 10,
      progress: [
        {'id': 'lesson-1', 'status': 1},
        {'id': 'lesson-2', 'status': 2}
      ],
      assessments: [
        {
          'bySubject': {
            'رياضيات': {'total': 10, 'correct': 4}
          }
        }
      ],
    );
    expect(
        results.any(
            (r) => r['action'] == 'assessments' && r['reason']!.contains('40')),
        isTrue);
    expect(
        results.any(
            (r) => r['action'] == 'progress' && r['reason']!.contains('1')),
        isTrue);
  });

  test('insufficient evidence does not trigger weak-subject recommendation',
      () {
    final results = StudentDashboardRecommendations.build(
      tasks: [],
      goals: [
        {'archived': false}
      ],
      journeys: [],
      sessions: [],
      integrity: {},
      now: now,
      assessments: [
        {
          'bySubject': {
            'علوم': {'total': 2, 'correct': 0}
          }
        }
      ],
    );
    expect(results.any((r) => r['action'] == 'assessments'), isFalse);
  });

  test('existing recommendation priority is retained with additional signals',
      () {
    final results = StudentDashboardRecommendations.build(
      tasks: [
        {'date': '2026-11-18', 'done': false}
      ],
      goals: [],
      journeys: [],
      sessions: [],
      integrity: {'brokenLinks': 1},
      now: now,
      progress: [
        {'id': 'x', 'status': 1}
      ],
      limit: 10,
    );
    expect(results.first['action'], 'refresh');
    expect(results[1]['action'], 'urgent');
  });
}
