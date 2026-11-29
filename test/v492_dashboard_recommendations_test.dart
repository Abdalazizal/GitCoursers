import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_recommendations.dart';

void main() {
  final now = DateTime(2026, 11, 19, 9);
  test('prioritizes integrity and overdue work with transparent reasons', () {
    final tasks = <Map<String, dynamic>>[
      {'date': '2026-11-18', 'done': false},
      {'date': '2026-11-19', 'done': false},
    ];
    final results = StudentDashboardRecommendations.build(
        tasks: tasks,
        goals: [],
        journeys: [],
        sessions: [],
        integrity: {'brokenLinks': 2},
        now: now);
    expect(results.first['action'], 'refresh');
    expect(results[1]['action'], 'urgent');
    expect(results[2]['action'], 'tasks');
    expect(tasks.length, 2);
  });

  test('unfinished journey and missing active goals are actionable', () {
    final results = StudentDashboardRecommendations.build(tasks: [], goals: [
      {'archived': true}
    ], journeys: [
      {
        'steps': [
          {'done': false}
        ]
      }
    ], sessions: [], integrity: {}, now: now);
    expect(results.any((r) => r['title']!.contains('الرحلات')), isTrue);
    expect(results.any((r) => r['title']!.contains('هدف')), isTrue);
  });

  test('limits suggestions and provides fallback', () {
    final result = StudentDashboardRecommendations.build(tasks: [], goals: [
      {'archived': false}
    ], journeys: [], sessions: [], integrity: {}, now: now);
    expect(result.single['action'], 'new_task');
    expect(
        StudentDashboardRecommendations.build(
            tasks: [],
            goals: [],
            journeys: [],
            sessions: [],
            integrity: {},
            now: now,
            limit: 0),
        isEmpty);
  });
}
