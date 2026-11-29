import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_goals.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';

void main() {
  test('linked journey counts only completed steps with timestamps', () {
    final now = DateTime(2026, 11, 18);
    final goals = HomeGoals.add([],
        id: 'goal_1',
        title: 'إنجاز رحلتين',
        metric: 'journey_steps',
        target: 2,
        start: DateTime(2026, 11, 1),
        due: DateTime(2026, 11, 30));
    final journeys = <Map<String, dynamic>>[
      {
        'id': 'j1',
        'goalId': 'goal_1',
        'steps': [
          {'id': 's1', 'done': true, 'completedAt': '2026-11-18T10:00:00Z'},
          {'id': 's2', 'done': false, 'completedAt': null},
        ]
      },
      {
        'id': 'j2',
        'goalId': 'another',
        'steps': [
          {'id': 's1', 'done': true, 'completedAt': '2026-11-18T10:00:00Z'},
        ]
      },
    ];
    final measured = HomeGoals.measure(goals.single,
        tasks: [],
        progress: [],
        focus: [],
        assessments: [],
        journeys: journeys,
        now: now);
    expect(measured['current'], 1);
    expect(measured['remaining'], 1);
  });

  test('journey validation rejects malformed goal association', () {
    final draft = <String, dynamic>{
      'id': 'j1',
      'title': 'رحلة',
      'date': '2026-11-18',
      'createdAt': '2026-11-18T10:00:00Z',
      'minutes': 5,
      'durationSeconds': 300,
      'goalId': '',
      'steps': [],
    };
    expect(HomeJourney.validate([draft]), isNotEmpty);
    draft['goalId'] = 'goal_1';
    expect(HomeJourney.validate([draft]), isEmpty);
  });
}
