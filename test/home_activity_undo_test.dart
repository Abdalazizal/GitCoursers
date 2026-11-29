import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_view.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';

void main() {
  final now = DateTime.utc(2026, 11, 16, 12);
  final before = <Map<String, dynamic>>[
    {
      'id': 'a',
      'nodeId': 'l1',
      'title': 'مراجعة',
      'date': '2026-11-14',
      'minutes': 30,
      'done': false
    },
  ];
  final moved = <Map<String, dynamic>>[
    {
      'id': 'a',
      'nodeId': 'l1',
      'title': 'مراجعة',
      'date': '2026-11-18',
      'minutes': 30,
      'done': false
    },
  ];
  final finished = <Map<String, dynamic>>[
    {
      'id': 'a',
      'nodeId': 'l1',
      'title': 'مراجعة',
      'date': '2026-11-14',
      'minutes': 30,
      'done': true,
      'completedAt': now.toIso8601String()
    },
  ];

  test(
      'undoing a reschedule restores the previous date and records the reversal',
      () {
    final journal = HomeEventLog.forPlanChange(
        previous: before, updated: moved, existing: [], now: now);
    final rescheduled = journal.singleWhere((e) => e['kind'] == 'rescheduled');
    expect(rescheduled['previousDate'], '2026-11-14');
    final restored = HomeActivityView.undo(
        journal: journal,
        plan: moved,
        eventId: rescheduled['id'] as String,
        now: now);
    expect(restored.single['date'], '2026-11-14');
    final after = HomeEventLog.forPlanChange(
        previous: moved,
        updated: restored,
        existing: journal,
        now: now.add(const Duration(minutes: 1)));
    expect(after.last['kind'], 'rescheduled');
    expect(after.length, journal.length + 1);
  });

  test('undoing a completion reopens the task', () {
    final journal = HomeEventLog.forPlanChange(
        previous: before, updated: finished, existing: [], now: now);
    final completed = journal.singleWhere((e) => e['kind'] == 'completed');
    final reopened = HomeActivityView.undo(
        journal: journal,
        plan: finished,
        eventId: completed['id'] as String,
        now: now);
    expect(reopened.single['done'], isFalse);
    expect(reopened.single.containsKey('completedAt'), isFalse);
  });

  test('undo is refused when a later change touched the same task', () {
    final first = HomeEventLog.forPlanChange(
        previous: before, updated: moved, existing: [], now: now);
    final evenLater = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'مراجعة',
        'date': '2026-11-20',
        'minutes': 30,
        'done': false
      },
    ];
    final journal = HomeEventLog.forPlanChange(
        previous: moved,
        updated: evenLater,
        existing: first,
        now: now.add(const Duration(minutes: 1)));
    final firstId =
        first.singleWhere((e) => e['kind'] == 'rescheduled')['id'] as String;
    expect(
        () => HomeActivityView.undo(
            journal: journal, plan: evenLater, eventId: firstId, now: now),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('لاحقة'))));
  });

  test(
      'undo is refused when the task no longer shows the state the entry produced',
      () {
    final journal = HomeEventLog.forPlanChange(
        previous: before, updated: moved, existing: [], now: now);
    final id = journal.single['id'] as String;
    final elsewhere = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'مراجعة',
        'date': '2026-11-21',
        'minutes': 30,
        'done': false
      },
    ];
    expect(
        () => HomeActivityView.undo(
            journal: journal, plan: elsewhere, eventId: id, now: now),
        throwsFormatException);
    expect(
        () => HomeActivityView.undo(
            journal: journal, plan: moved, eventId: 'absent', now: now),
        throwsFormatException);
  });

  test('an entry from before previousDate existed cannot be undone', () {
    final journal = [
      {
        'id': 'old',
        'kind': 'rescheduled',
        'entityId': 'a',
        'title': 'مراجعة',
        'at': now.toIso8601String(),
        'date': '2026-11-18'
      },
    ];
    expect(
        () => HomeActivityView.undo(
            journal: journal, plan: moved, eventId: 'old', now: now),
        throwsA(isA<FormatException>()
            .having((e) => e.message, 'message', contains('غير محفوظ'))));
  });

  test('subject is found from the lesson or the task lesson and filters both',
      () {
    final nodes = <Map<String, dynamic>>[
      {'id': 'sec', 'level': 0, 'title': 'علوم', 'parentId': null},
      {'id': 'phys', 'level': 1, 'title': 'فيزياء', 'parentId': 'sec'},
      {'id': 'chem', 'level': 1, 'title': 'كيمياء', 'parentId': 'sec'},
      {'id': 'l1', 'level': 5, 'title': 'درس الحركة', 'parentId': 'phys'},
      {'id': 'l2', 'level': 5, 'title': 'درس الروابط', 'parentId': 'chem'},
    ];
    final plan = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'l1',
        'title': 'مراجعة',
        'date': '2026-11-14',
        'minutes': 30,
        'done': false
      },
    ];
    final events = <Map<String, dynamic>>[
      {'id': 'e1', 'type': 'task', 'entityId': 'a'},
      {'id': 'e2', 'type': 'lesson', 'entityId': 'l2'},
      {'id': 'e3', 'type': 'focus', 'entityId': 'none'},
    ];
    expect(HomeActivityView.subjectOf(events[0], plan: plan, nodes: nodes),
        'فيزياء');
    expect(HomeActivityView.subjectOf(events[1], plan: plan, nodes: nodes),
        'كيمياء');
    expect(HomeActivityView.subjectOf(events[2], plan: plan, nodes: nodes),
        isNull);
    expect(
        HomeActivityView.inSubject(events, 'فيزياء', plan: plan, nodes: nodes)
            .map((e) => e['id']),
        ['e1']);
  });

  test(
      'task status filter separates completed from open and hides non-task entries',
      () {
    final events = <Map<String, dynamic>>[
      {'id': '1', 'type': 'task'},
      {'id': '2', 'type': 'action', 'kind': 'completed'},
      {'id': '3', 'type': 'action', 'kind': 'rescheduled'},
      {'id': '4', 'type': 'lesson'},
      {'id': '5', 'type': 'action', 'kind': 'reopened'},
    ];
    expect(HomeActivityView.byTaskStatus(events, 'all').length, 5);
    expect(
        HomeActivityView.byTaskStatus(events, 'completed').map((e) => e['id']),
        ['1', '2']);
    expect(HomeActivityView.byTaskStatus(events, 'open').map((e) => e['id']),
        ['3', '5']);
    expect(() => HomeActivityView.byTaskStatus(events, 'late'),
        throwsArgumentError);
  });

  test('counts per type come from the records shown', () {
    final events = <Map<String, dynamic>>[
      {'id': '1', 'type': 'task'},
      {'id': '2', 'type': 'task'},
      {'id': '3', 'type': 'focus'},
    ];
    expect(HomeActivityView.countByType(events), {'task': 2, 'focus': 1});
    expect(HomeActivityView.countByType(const []), isEmpty);
  });
}
