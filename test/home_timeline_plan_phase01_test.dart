import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_timeline_plan.dart';
import 'package:smart_horizons_academy/core/calendar/academic_calendar.dart';

void main() {
  final tasks = <Map<String, dynamic>>[
    {
      'id': 'task_1',
      'nodeId': 'manual:task_1',
      'title': 'قراءة الفيزياء',
      'date': '2026-11-14',
      'minutes': 45,
      'done': false
    }
  ];
  final start = DateTime(2026, 11, 14, 9);
  test('creates one linked appointment without changing plan or mastery', () {
    final proposal = HomeTimelinePlan.propose(
        tasks: tasks,
        sessions: [],
        calendar: [],
        taskId: 'task_1',
        startsAt: start);
    expect(proposal.created, isTrue);
    expect(proposal.conflictTitles, isEmpty);
    expect(proposal.sessions, hasLength(1));
    expect(proposal.sessions.single['sourcePlanId'], 'task_1');
    expect(proposal.sessions.single['done'], false);
    expect(tasks.single['done'], false);
  });
  test('moving same linked session preserves identity and does not duplicate',
      () {
    final initial = HomeTimelinePlan.propose(
        tasks: tasks,
        sessions: [],
        calendar: [],
        taskId: 'task_1',
        startsAt: start);
    final moved = HomeTimelinePlan.propose(
        tasks: tasks,
        sessions: initial.sessions,
        calendar: [],
        taskId: 'task_1',
        startsAt: DateTime(2026, 11, 14, 11, 30));
    expect(moved.created, isFalse);
    expect(moved.sessions, hasLength(1));
    expect(moved.sessions.single['id'], initial.sessions.single['id']);
    expect(moved.sessions.single['startsAt'], contains('11:30'));
  });
  test('overlap is identified but never auto-applied without confirmation', () {
    final previous = <Map<String, dynamic>>[
      {
        'id': 'other',
        'title': 'اختبار',
        'startsAt': DateTime(2026, 11, 14, 9, 15).toIso8601String(),
        'durationMinutes': 30,
        'priority': 'normal',
        'done': false
      }
    ];
    final proposal = HomeTimelinePlan.propose(
        tasks: tasks,
        sessions: previous,
        calendar: [],
        taskId: 'task_1',
        startsAt: start);
    expect(proposal.conflictTitles, ['اختبار']);
    expect(previous, hasLength(1));
  });
  test('academic calendar collisions are disclosed before any write', () {
    final calendar = [
      AcademicCalendar.create(
          id: 'exam_1',
          title: 'اختبار نهاية الفصل',
          startsAt: DateTime(2026, 11, 14, 9, 15),
          endsAt: DateTime(2026, 11, 14, 10),
          type: 'exam')
    ];
    final proposal = HomeTimelinePlan.propose(
        tasks: tasks,
        sessions: [],
        calendar: calendar,
        taskId: 'task_1',
        startsAt: start);
    expect(proposal.conflictTitles, contains('اختبار نهاية الفصل'));
    expect(calendar, hasLength(1));
  });
  test('rejects completed, other-day and ambiguous tasks', () {
    expect(
        () => HomeTimelinePlan.propose(
            tasks: tasks,
            sessions: [],
            calendar: [],
            taskId: 'task_1',
            startsAt: DateTime(2026, 11, 15, 10)),
        throwsFormatException);
    expect(
        () => HomeTimelinePlan.propose(tasks: [
              {...tasks.single, 'done': true}
            ], sessions: [], calendar: [], taskId: 'task_1', startsAt: start),
        throwsFormatException);
    final duplicateLinks = [
      for (final suffix in ['a', 'b'])
        {
          'id': suffix,
          'title': 'Linked',
          'sourcePlanId': 'task_1',
          'startsAt': start.toIso8601String(),
          'durationMinutes': 45,
          'priority': 'normal',
          'done': false,
        }
    ];
    expect(
        () => HomeTimelinePlan.propose(
            tasks: tasks,
            sessions: duplicateLinks,
            calendar: [],
            taskId: 'task_1',
            startsAt: start),
        throwsFormatException);
  });
}
