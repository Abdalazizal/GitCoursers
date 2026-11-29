import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final today = DateTime(2026, 11, 13, 15, 30);
  final tasks = <Map<String, dynamic>>[
    {
      'id': 'a',
      'nodeId': 'n1',
      'title': 'أقدم',
      'date': '2026-11-10',
      'minutes': 30,
      'done': false
    },
    {
      'id': 'b',
      'nodeId': 'n2',
      'title': 'اليوم',
      'date': '2026-11-13',
      'minutes': 45,
      'done': false
    },
    {
      'id': 'c',
      'nodeId': 'n3',
      'title': 'مكتملة',
      'date': '2026-11-13',
      'minutes': 20,
      'done': true,
      'completedAt': '2026-11-13T12:00:00'
    },
    {
      'id': 'd',
      'nodeId': 'n4',
      'title': 'لاحقة',
      'date': '2026-11-14',
      'minutes': 60,
      'done': false
    },
    {
      'id': 'bad',
      'nodeId': 'n5',
      'title': 'تاريخ غير صالح',
      'date': '2026-02-30',
      'minutes': 10,
      'done': false
    },
  ];

  test('rejects non-calendar and ill-formed dates', () {
    expect(HomeHub.validDate('2026-02-30'), isNull);
    expect(HomeHub.validDate('2026-2-3'), isNull);
    expect(HomeHub.validDate('not-date'), isNull);
    expect(HomeHub.day(DateTime(2026, 2, 3)), '2026-02-03');
  });

  test('daily tasks and planned-minute summary ignore invalid records', () {
    expect(HomeHub.tasksForDay(tasks, today).map((e) => e['id']), ['b', 'c']);
    expect(HomeHub.dailyStats(tasks, today), {
      'total': 2,
      'completed': 1,
      'remaining': 1,
      'plannedMinutes': 65,
      'completedMinutes': 20,
      'plannedSeconds': 3900,
      'completedSeconds': 1200,
    });
  });

  test('urgent sorts oldest uncompleted tasks only', () {
    expect(HomeHub.urgent(tasks, today).map((e) => e['id']), ['a']);
  });

  test('task completion preserves initial timestamp and supports reopening',
      () {
    final once =
        HomeHub.completeTask(tasks, 'b', true, DateTime(2026, 11, 13, 12));
    expect(once[1]['completedAt'], '2026-11-13T12:00:00.000');
    final twice = HomeHub.completeTask(once, 'b', true, DateTime(2026, 11, 14));
    expect(twice[1]['completedAt'], once[1]['completedAt']);
    final undone = HomeHub.completeTask(twice, 'b', false, today);
    expect(undone[1]['done'], false);
    expect(undone[1].containsKey('completedAt'), false);
    expect(tasks[1]['done'], false,
        reason: 'input records must not be mutated');
    expect(() => HomeHub.completeTask(tasks, 'missing', true, today),
        throwsFormatException);
  });

  test('rescheduling changes only target date and preserves stable ID', () {
    final result = HomeHub.rescheduleTask(tasks, 'a', DateTime(2026, 12, 1));
    expect(result.first['id'], 'a');
    expect(result.first['date'], '2026-12-01');
    expect(result[1]['date'], '2026-11-13');
    expect(tasks.first['date'], '2026-11-10');
  });

  test('quick task has valid study plan schema and rejects duplicates', () {
    final result = HomeHub.createQuickTask(
        tasks, ' مراجعة الكيمياء ', today, 25,
        id: 'manual1');
    expect(result.last, containsPair('nodeId', 'manual:manual1'));
    expect(result.last, containsPair('title', 'مراجعة الكيمياء'));
    expect(result.last, containsPair('done', false));
    expect(() => HomeHub.createQuickTask(tasks, 'x', today, 30, id: 'a'),
        throwsFormatException);
    expect(() => HomeHub.createQuickTask(tasks, '', today, 30, id: 'other'),
        throwsFormatException);
    // V4.45: one minute is a valid duration; zero and >480 are not.
    expect(HomeHub.createQuickTask(tasks, 'x', today, 1, id: 'one').last,
        containsPair('minutes', 1));
    expect(() => HomeHub.createQuickTask(tasks, 'x', today, 0, id: 'other'),
        throwsFormatException);
    expect(() => HomeHub.createQuickTask(tasks, 'x', today, 481, id: 'other'),
        throwsFormatException);
  });

  test('settings normalize goal and shortcuts without duplicate keys', () {
    final valid = HomeHub.normalizeSettings({
      'dailyGoalMinutes': 90,
      'shortcuts': ['books', 'books', 'fake', 'planner'],
      'showActivity': false,
    });
    expect(valid['dailyGoalMinutes'], 90);
    expect(valid['shortcuts'], ['books', 'planner']);
    expect(valid['showActivity'], false);
    expect(
        HomeHub.normalizeSettings({'dailyGoalMinutes': -9})['dailyGoalMinutes'],
        60);
    expect(
        HomeHub.normalizeSettings(null)['shortcuts'], HomeHub.defaultShortcuts);
  });

  test(
      'V3.56 layout migration appends new tools but preserves existing hidden cards',
      () {
    final old = HomeHub.normalizeSettings({
      'layoutCards': ['today', 'shortcuts'],
    });
    expect(old['layoutSchemaVersion'], 2);
    expect(
        old['layoutCards'],
        containsAll([
          'today',
          'shortcuts',
          'goals',
          'smart_day',
          'resume',
          'quick_actions'
        ]));
    expect((old['layoutCards'] as List).contains('summary'), false);
    final newer = HomeHub.normalizeSettings({
      ...old,
      'layoutCards': ['today'],
    });
    expect(newer['layoutCards'], ['today']);
  });

  test('recommendations prioritize overdue then today then active lesson', () {
    final rows = HomeHub.recommendations(
        tasks: tasks,
        nodes: [
          {'id': 'n6', 'title': 'درس نشط'},
        ],
        progress: [
          {'id': 'n6', 'status': 1},
        ],
        weakSubjects: [
          {'subject': 'فيزياء', 'percent': 50},
          {'subject': 'تاريخ', 'percent': 85},
        ],
        now: today);
    expect(rows.map((e) => e['title']), ['أقدم', 'اليوم', 'درس نشط', 'فيزياء']);
  });

  test('weak-subject threshold matches UnifiedProgress at 60 percent', () {
    final rows = HomeHub.recommendations(
        tasks: [],
        nodes: [],
        progress: [],
        weakSubjects: [
          {'subject': 'حد', 'percent': 59},
          {'subject': 'حد آخر', 'percent': 60},
          {'subject': 'بين', 'percent': 65},
        ],
        now: DateTime(2026, 11, 13));
    expect(rows.map((e) => e['title']), ['حد']);
  });

  test('activity combines real recorded timestamps newest first', () {
    final rows = HomeHub.activity(tasks: tasks, progress: [
      {'id': 'n1', 'status': 2, 'updatedAt': '2026-11-12T14:00:00'},
    ], nodes: [
      {'id': 'n1', 'title': 'الفيزياء'},
    ], assessments: [
      {'id': 'x', 'percent': 72, 'completedAt': '2026-11-13T08:00:00'},
    ]);
    expect(rows.map((e) => e['type']), ['task', 'assessment', 'lesson']);
    expect(rows[1]['detail'], 'نتيجة تذكر ذاتي: 72%');
    expect(
        HomeHub.activity(
            tasks: const [],
            progress: const [],
            nodes: const [],
            assessments: const []),
        isEmpty);
  });

  test('weekly completed timestamps respect current week', () {
    final counts = HomeHub.weeklyCompletions([
      {'done': true, 'completedAt': '2026-11-09T08:00:00'},
      {'done': true, 'completedAt': '2026-11-13T12:00:00'},
      {'done': false, 'completedAt': '2026-11-13T12:00:00'},
      {'done': true, 'completedAt': '2026-11-06T12:00:00'},
    ], today);
    expect(counts, [1, 0, 0, 0, 1, 0, 0]);
  });
}
