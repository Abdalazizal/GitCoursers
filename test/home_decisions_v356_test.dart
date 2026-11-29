import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_decisions.dart';
import 'package:smart_horizons_academy/core/home/home_goals.dart';

void main() {
  test('capacity includes overdue tasks and warns without assuming learning',
      () {
    final c = HomeDecisions.capacity(tasks: [
      {'id': 'a', 'date': '2026-11-12', 'minutes': 90, 'done': false},
      {'id': 'b', 'date': '2026-11-13', 'minutes': 90, 'done': false},
      {'id': 'c', 'date': '2026-12-01', 'minutes': 400, 'done': false},
      {'id': 'd', 'date': '2026-11-14', 'minutes': 90, 'done': true},
    ], dailyMinutes: 60, horizonDays: 2, now: DateTime(2026, 11, 13));
    expect(c['requiredMinutes'], 180);
    expect(c['availableMinutes'], 120);
    expect(c['overloaded'], true);
    expect(c['excessMinutes'], 60);
  });
  test('underpaced goal contributes transparent bounded priority boost', () {
    final goal = HomeGoals.add([],
        id: 'g',
        title: 'درس كل يوم',
        metric: 'lessons',
        target: 8,
        start: DateTime(2026, 11, 10),
        due: DateTime(2026, 11, 16));
    final ranked = <Map<String, dynamic>>[
      {
        'type': 'task',
        'id': 't',
        'title': 'مهمة',
        'reason': 'موعدها قريب',
        'score': 82,
        'minutes': 25
      },
      {
        'type': 'lesson',
        'id': 'l',
        'title': 'درس',
        'reason': 'درس بدأته',
        'score': 75,
        'minutes': 25
      },
    ];
    final rankedWithGoals = HomeDecisions.withGoals(
        ranked: ranked,
        goals: goal,
        tasks: [],
        progress: [
          {'id': 'a', 'status': 2, 'completedAt': '2026-11-12T12:00:00'}
        ],
        focus: [],
        assessments: [],
        now: DateTime(2026, 11, 13));
    expect(rankedWithGoals.first['id'], 'l');
    expect(rankedWithGoals.first['reason'], contains('الهدف'));
    expect(ranked.first['score'], 82);
  });
}
