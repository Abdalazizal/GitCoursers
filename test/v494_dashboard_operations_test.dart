import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_operations.dart';

void main() {
  test('dashboard counts independent operational sources without mutations',
      () {
    final now = DateTime.utc(2026, 11, 19, 12);
    final goals = <Map<String, dynamic>>[
      {'id': 'g1', 'title': 'هدف', 'archived': false}
    ];
    final journeys = <Map<String, dynamic>>[
      {
        'id': 'j1',
        'steps': [
          {'done': true},
          {'done': false}
        ]
      }
    ];
    final sessions = <Map<String, dynamic>>[
      {
        'title': 'مراجعة',
        'startsAt': now.add(const Duration(hours: 2)).toIso8601String(),
        'durationMinutes': 30,
        'priority': 'normal',
        'done': false,
      }
    ];
    final result = StudentDashboardOperations.summarize(
        goals: goals,
        journeys: journeys,
        sessions: sessions,
        focus: [
          {'seconds': 125}
        ],
        now: now);
    expect(result['activeGoals'], 1);
    expect(result['openJourneys'], 1);
    expect(result['remainingSteps'], 1);
    expect(result['upcomingSessions'], 1);
    expect(result['focusMinutes'], 2);
    expect(journeys.single['steps'], [
      {'done': true},
      {'done': false}
    ]);
  });

  test('corrupt records are reported without throwing or deleting', () {
    final result = StudentDashboardOperations.summarize(goals: [
      {'id': 5}
    ], journeys: [
      {'id': 'j', 'steps': 'invalid'}
    ], sessions: [
      {'startsAt': 'bad'}
    ], focus: [
      {'seconds': -5}
    ], now: DateTime.utc(2026));
    expect(result['invalidRecords'], 4);
    expect(result['focusMinutes'], 0);
  });
}
