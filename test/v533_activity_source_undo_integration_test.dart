import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_view.dart';
import 'package:smart_horizons_academy/core/home/home_activity_reference.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';

void main() {
  final now = DateTime.utc(2026, 11, 19, 9);
  final original = <Map<String, dynamic>>[
    {
      'id': 'task-1',
      'title': 'مراجعة',
      'date': '2026-11-20',
      'minutes': 30,
      'done': false,
      'startAt': '2026-11-20T09:15:00.000',
      'notes': 'قبل',
    }
  ];
  test(
      'edit undo restores exact notes and duration without touching another task',
      () {
    final changed = <Map<String, dynamic>>[
      {
        ...original.single,
        'title': 'مراجعة متقدمة',
        'minutes': 45,
        'notes': 'بعد'
      },
    ];
    final journal = HomeEventLog.forPlanChange(
        previous: original, updated: changed, existing: [], now: now);
    final edit = journal.singleWhere((e) => e['kind'] == 'edited');
    expect(edit['beforeTask'], original.single);
    final withOther = [
      ...changed,
      {'id': 'task-2', 'title': 'مستقلة'}
    ];
    final restored = HomeActivityView.undo(
        journal: journal,
        plan: withOther,
        eventId: edit['id'] as String,
        now: now);
    expect(restored.first, original.single);
    expect(restored.last, withOther.last);
  });
  test('undo rejects stale row after an unjournaled change', () {
    final changed = <Map<String, dynamic>>[
      {...original.single, 'notes': 'محدث', 'title': 'جديد'}
    ];
    final journal = HomeEventLog.forPlanChange(
        previous: original, updated: changed, existing: [], now: now);
    final edit = journal.singleWhere((e) => e['kind'] == 'edited');
    expect(
        () => HomeActivityView.undo(
            journal: journal,
            plan: [
              {...changed.single, 'notes': 'تغيير أحدث'}
            ],
            eventId: edit['id'] as String,
            now: now),
        throwsFormatException);
  });
  test('reschedule undo restores minute-level startAt', () {
    final moved = <Map<String, dynamic>>[
      {
        ...original.single,
        'date': '2026-11-21',
        'startAt': '2026-11-21T14:37:00.000',
      }
    ];
    final journal = HomeEventLog.forPlanChange(
        previous: original, updated: moved, existing: [], now: now);
    final event = journal.singleWhere((e) => e['kind'] == 'rescheduled');
    final restored = HomeActivityView.undo(
        journal: journal,
        plan: moved,
        eventId: event['id'] as String,
        now: now);
    expect(restored.single['startAt'], original.single['startAt']);
  });
  test('duplicate source identifiers are refused, not guessed', () {
    final resolved = HomeActivityReference.resolve(event: {
      'type': 'task',
      'entityId': 'task-1'
    }, tasks: [
      original.single,
      {...original.single}
    ], nodes: [], progress: [], assessments: [], focus: []);
    expect(resolved, isNull);
  });
  test('journal and activity processing scales to thousands of rows', () {
    final many = List.generate(
        4000,
        (i) => <String, dynamic>{
              'id': 't$i',
              'title': 'مهمة $i',
              'date': '2026-11-20',
              'minutes': 10,
              'done': false,
            });
    final timer = Stopwatch()..start();
    final journal = HomeEventLog.forPlanChange(
        previous: many,
        updated: [
          ...many.take(3999),
          {...many.last, 'title': 'معدلة'}
        ],
        existing: [],
        now: now);
    timer.stop();
    expect(journal.length, 1);
    // Diagnostic only: hardware-dependent duration is not an acceptance gate.
    // ignore: avoid_print
    print('V5.33 4000-task journal scan: ${timer.elapsedMilliseconds}ms');
  });
}
