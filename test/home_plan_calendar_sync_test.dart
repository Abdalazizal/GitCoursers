import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/plan_session_sync.dart';

void main() {
  final old = [
    {
      'id': 'p1',
      'nodeId': 'n1',
      'title': 'درس',
      'date': '2026-11-13',
      'minutes': 30,
      'done': false
    },
  ];
  final sessions = [
    {
      'id': 'plan:p1',
      'sourcePlanId': 'p1',
      'title': 'درس',
      'startsAt': '2026-11-13T17:00:00',
      'done': false
    },
    {
      'id': 'free',
      'title': 'جلسة أخرى',
      'startsAt': '2026-11-13T18:00:00',
      'done': false
    },
  ];
  test('completion updates linked calendar but not unrelated sessions', () {
    final updated = [
      {...old.single, 'done': true}
    ];
    final result = PlanSessionSync.reflectPlanChanges(old, updated, sessions);
    expect(result.first['done'], true);
    expect(result.last['done'], false);
    expect(sessions.first['done'], false);
  });
  test('rescheduling preserves calendar hour and custom edits', () {
    final updated = [
      {...old.single, 'date': '2026-11-15'}
    ];
    final changed = PlanSessionSync.reflectPlanChanges(old, updated, sessions);
    expect(changed.first['startsAt'], '2026-11-15T17:00:00.000');
    final manuallyMoved = [
      {...sessions.first, 'startsAt': '2026-11-14T08:00:00'}
    ];
    expect(
        PlanSessionSync.reflectPlanChanges(old, updated, manuallyMoved)
            .first['startsAt'],
        '2026-11-14T08:00:00');
  });
}
