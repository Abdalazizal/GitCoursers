import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_task_actions.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/plan_session_sync.dart';

void main() {
  final initial = <Map<String, dynamic>>[
    {
      'id': 'lesson:a',
      'nodeId': 'lesson-a',
      'title': 'مراجعة الفيزياء',
      'date': '2026-11-14',
      'minutes': 40,
      'done': false,
    }
  ];
  test('edits the exact task preserving its ID and original data', () {
    final next = HomeTaskActions.edit(initial, 'lesson:a',
        title: ' مراجعة الجبر ', minutes: 45, date: DateTime(2026, 11, 15));
    expect(next.single['id'], 'lesson:a');
    expect(next.single['nodeId'], 'lesson-a');
    expect(next.single['date'], '2026-11-15');
    expect(next.single['title'], 'مراجعة الجبر');
    expect(initial.single['title'], 'مراجعة الفيزياء');
    expect(StudyPlan.validate(next), isEmpty);
    final journal = HomeEventLog.forPlanChange(
        previous: initial,
        updated: next,
        existing: [],
        now: DateTime.utc(2026, 11, 14));
    expect(journal.map((e) => e['kind']), ['rescheduled', 'edited']);
  });
  test('invalid edits are rejected without changing source', () {
    expect(
        () => HomeTaskActions.edit(initial, 'lesson:a',
            title: '  ', minutes: 30, date: DateTime(2026, 11, 15)),
        throwsFormatException);
    expect(
        () => HomeTaskActions.edit(initial, 'absent',
            title: 'x', minutes: 30, date: DateTime(2026, 11, 15)),
        throwsFormatException);
    expect(
        () => HomeTaskActions.edit(initial, 'lesson:a',
            title: 'x', minutes: 481, date: DateTime(2026, 11, 15)),
        throwsFormatException);
    expect(initial.single['minutes'], 40);
  });
  test('splitting preserves minutes, produces a stable second task, and audits',
      () {
    final next = HomeTaskActions.split(initial, 'lesson:a',
        newId: 'part:b', firstMinutes: 15);
    expect(next.map((e) => e['minutes']), [15, 25]);
    expect(next.first['nodeId'], 'lesson-a');
    expect(next.last['nodeId'], 'manual:part:b');
    expect(next.last['done'], false);
    expect(next.last['splitFromId'], 'lesson:a');
    expect(StudyPlan.validate(next), isEmpty);
    final journal = HomeEventLog.forPlanChange(
        previous: initial,
        updated: next,
        existing: [],
        now: DateTime.utc(2026, 11, 14));
    expect(journal.map((e) => e['kind']), ['edited', 'created']);
  });
  test('cannot split done or tiny task or duplicate ID', () {
    expect(
        () => HomeTaskActions.split(initial, 'lesson:a',
            newId: 'lesson:a', firstMinutes: 20),
        throwsFormatException);
    expect(
        () => HomeTaskActions.split(initial, 'lesson:a',
            newId: 'new', firstMinutes: 39),
        throwsFormatException);
    final done = [
      {...initial.first, 'done': true}
    ];
    expect(
        () => HomeTaskActions.split(done, 'lesson:a',
            newId: 'new', firstMinutes: 20),
        throwsFormatException);
  });
  test('calendar follows untouched generated session, not a manual override',
      () {
    final next = HomeTaskActions.split(initial, 'lesson:a',
        newId: 'new', firstMinutes: 15);
    final linked = <Map<String, dynamic>>[
      {
        'id': 'session:1',
        'sourcePlanId': 'lesson:a',
        'title': 'مراجعة الفيزياء',
        'startsAt': '2026-11-14T13:00:00',
        'durationMinutes': 40,
        'done': false,
      }
    ];
    final calendar = PlanSessionSync.reflectPlanChanges(initial, next, linked);
    expect(calendar.single['durationMinutes'], 15);
    expect(linked.single['durationMinutes'], 40);
    final custom = [
      {...linked.single, 'durationMinutes': 35}
    ];
    expect(
        PlanSessionSync.reflectPlanChanges(initial, next, custom)
            .single['durationMinutes'],
        35);
  });
}
