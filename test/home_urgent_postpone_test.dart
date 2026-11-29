import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';
import 'package:smart_horizons_academy/core/home/home_task_actions.dart';

void main() {
  final now = DateTime.utc(2026, 11, 16, 12);
  final plan = <Map<String, dynamic>>[
    {
      'id': 'a',
      'nodeId': 'lesson-a',
      'title': 'مراجعة',
      'date': '2026-11-14',
      'minutes': 40,
      'done': false
    },
    {
      'id': 'b',
      'nodeId': 'lesson-b',
      'title': 'تمرين',
      'date': '2026-11-14',
      'minutes': 30,
      'done': true
    },
  ];

  test('postpones an overdue task keeping its ID and recording the reason', () {
    final next = HomeTaskActions.postpone(plan, 'a',
        to: DateTime.utc(2026, 11, 19, 12),
        now: now,
        reason: ' تعارض مع موعد ');
    expect(next.length, plan.length);
    expect(next.first['id'], 'a');
    expect(next.first['date'], '2026-11-19');
    expect(next.first['postponedFrom'], '2026-11-14');
    expect(next.first['postponeReason'], 'تعارض مع موعد');
    expect(plan.first['date'], '2026-11-14');
    final journal = HomeEventLog.forPlanChange(
        previous: plan, updated: next, existing: [], now: now);
    expect(journal.map((e) => e['kind']), ['rescheduled']);
  });

  test('a second postponement keeps the original date as postponedFrom', () {
    final once = HomeTaskActions.postpone(plan, 'a',
        to: DateTime.utc(2026, 11, 17, 12), now: now, reason: 'وقت غير كافٍ');
    final twice = HomeTaskActions.postpone(once, 'a',
        to: DateTime.utc(2026, 11, 20, 12), now: now, reason: 'أولوية أخرى');
    expect(twice.first['postponedFrom'], '2026-11-14');
    expect(twice.first['postponeReason'], 'أولوية أخرى');
  });

  test('invalid postponements are rejected without changing the source', () {
    expect(
        () => HomeTaskActions.postpone(plan, 'a',
            to: DateTime.utc(2026, 11, 19, 12), now: now, reason: '  '),
        throwsFormatException);
    expect(
        () => HomeTaskActions.postpone(plan, 'a',
            to: DateTime.utc(2026, 11, 16, 12), now: now, reason: 'x'),
        throwsFormatException);
    expect(
        () => HomeTaskActions.postpone(plan, 'b',
            to: DateTime.utc(2026, 11, 19, 12), now: now, reason: 'x'),
        throwsFormatException);
    expect(
        () => HomeTaskActions.postpone(plan, 'absent',
            to: DateTime.utc(2026, 11, 19, 12), now: now, reason: 'x'),
        throwsFormatException);
    expect(plan.first.containsKey('postponeReason'), isFalse);
  });

  test('split keeps the first block on the original ID and totals the minutes',
      () {
    final next =
        HomeTaskActions.split(plan, 'a', newId: 'a:split:1', firstMinutes: 15);
    expect(next.length, 3);
    expect(next[0]['id'], 'a');
    expect(next[0]['minutes'], 15);
    expect(next[1]['id'], 'a:split:1');
    expect(next[1]['minutes'], 25);
    expect(next[1]['splitFromId'], 'a');
  });

  test('split rejects blocks under five minutes and duplicate IDs', () {
    expect(() => HomeTaskActions.split(plan, 'a', newId: 'x', firstMinutes: 4),
        throwsFormatException);
    expect(() => HomeTaskActions.split(plan, 'a', newId: 'x', firstMinutes: 36),
        throwsFormatException);
    expect(() => HomeTaskActions.split(plan, 'a', newId: 'b', firstMinutes: 15),
        throwsFormatException);
    expect(() => HomeTaskActions.split(plan, 'b', newId: 'x', firstMinutes: 15),
        throwsFormatException);
  });
}
