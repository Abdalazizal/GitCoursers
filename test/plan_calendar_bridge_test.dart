import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/plan_calendar_bridge.dart';

void main() {
  final tasks = [
    {
      'id': 'task-1',
      'nodeId': 'lesson-1',
      'title': 'رياضيات',
      'date': '2026-11-20',
      'minutes': 30,
      'done': false
    },
    {
      'id': 'task-2',
      'nodeId': 'lesson-2',
      'title': 'فيزياء',
      'date': '2026-11-21',
      'minutes': 45,
      'done': true
    },
  ];

  test('imports unfinished tasks without modifying completed tasks', () {
    final sessions = PlanCalendarBridge.merge([], tasks);
    expect(sessions.length, 1);
    expect(sessions.single['startsAt'], '2026-11-20T17:00:00.000');
    expect(sessions.single['sourceNodeId'], 'lesson-1');
  });

  test('repeated imports do not duplicate sessions', () {
    final first = PlanCalendarBridge.merge([], tasks);
    final second = PlanCalendarBridge.merge(first, tasks);
    expect(second.length, first.length);
  });

  test('invalid session duration is rejected', () {
    expect(
        () => PlanCalendarBridge.merge([], [
              {'id': 'x', 'date': '2026-11-20', 'minutes': 0, 'done': false},
            ]),
        throwsFormatException);
  });
}
