import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/projects/project_schedule.dart';
import 'package:smart_horizons_academy/core/projects/project_tracker.dart';
import 'package:smart_horizons_academy/core/projects/project_workflow.dart';

// Dates are built with local-time constructors, so the results do not depend
// on the timezone of the machine running the tests.
String iso(int y, int m, int d) =>
    DateTime(y, m, d, 12).toUtc().toIso8601String();

Map<String, dynamic> project(String id, String title,
        {String? due,
        String? workflow,
        bool archived = false,
        List<Map<String, dynamic>> milestones = const []}) =>
    {
      ...ProjectTracker.createProject(
          id: id, title: title, now: DateTime.utc(2026, 11, 1)),
      'dueUtc': due,
      'workflow': workflow ?? 'idea',
      'archived': archived,
      'milestones': milestones,
    };

final now = DateTime(2026, 11, 16, 9);

void main() {
  final projects = [
    project('P1', 'مشروع أ', due: iso(2026, 11, 20), milestones: [
      {'id': 'm1', 'title': 'تصميم', 'due': '2026-11-18', 'done': false},
      {'id': 'm2', 'title': 'قديم', 'due': '2026-11-17', 'done': true},
    ]),
    project('P2', 'مشروع مكتمل', due: iso(2026, 11, 18), workflow: 'completed'),
    project('P3', 'بعيد', due: iso(2026, 12, 30)),
    project('P4', 'مؤرشف', due: iso(2026, 11, 19), archived: true),
  ];
  final tasks = [
    {
      'id': 'T1',
      'projectId': 'P1',
      'title': 'مهمة متأخرة',
      'status': 'todo',
      'dueUtc': iso(2026, 11, 10)
    },
    {
      'id': 'T2',
      'projectId': 'P1',
      'title': 'منجزة',
      'status': 'done',
      'dueUtc': iso(2026, 11, 12)
    },
    {
      'id': 'T3',
      'projectId': 'P2',
      'title': 'في مشروع مكتمل',
      'status': 'todo',
      'dueUtc': iso(2026, 11, 17)
    },
  ];

  test(
      'upcoming items: overdue included, done/completed/archived/far items excluded, sorted by day',
      () {
    final items = ProjectSchedule.items(projects, tasks, now: now);
    expect(items.map((i) => i['title']).toList(),
        ['مهمة متأخرة', 'تصميم', 'مشروع أ']);
    expect(items.map((i) => i['days']).toList(), [-6, 2, 4]);
  });

  test('horizon limits the list; a larger horizon includes the far project',
      () {
    final wide = ProjectSchedule.items(projects, tasks, now: now, horizon: 60);
    expect(wide.any((i) => i['title'] == 'بعيد'), isTrue);
    final narrow = ProjectSchedule.items(projects, tasks, now: now, horizon: 1);
    expect(narrow.map((i) => i['title']).toList(), ['مهمة متأخرة']);
  });

  test('reminders: 08:00 the day before and on the day; past times are skipped',
      () {
    final items = ProjectSchedule.items(projects, tasks, now: now);
    final list = ProjectSchedule.reminders(items, now: now);
    // Milestone 18th: 17th (غداً) and 18th; project 20th: 19th (غداً) and 20th.
    // The overdue task has no future reminder, so it adds nothing.
    expect(list.map((r) => r['body']).toList(),
        ['يُستحق غداً', 'يُستحق اليوم', 'يُستحق غداً', 'يُستحق اليوم']);
    expect(list.map((r) => r['title']).toList(),
        ['تصميم', 'تصميم', 'مشروع أ', 'مشروع أ']);
    expect((list.first['at'] as DateTime).day, 17);
    expect((list.first['at'] as DateTime).hour, ProjectSchedule.reminderHour);
    expect(list.map((r) => r['id']).toList(),
        [40000000, 40000001, 40000002, 40000003]);
  });

  test(
      'a reminder for a time still ahead today is kept, one already past is dropped',
      () {
    final item = [
      {
        'uid': 'x',
        'title': 'اليوم',
        'day': DateTime(2026, 11, 16),
        'days': 0,
        'kind': 'task'
      },
    ];
    // At 09:00 the 08:00 reminder for today has passed; yesterday's 08:00 has too.
    expect(ProjectSchedule.reminders(item, now: now), isEmpty);
    // At 07:00 today's 08:00 reminder is still ahead.
    final early =
        ProjectSchedule.reminders(item, now: DateTime(2026, 11, 16, 7));
    expect(early.map((r) => r['body']).toList(), ['يُستحق اليوم']);
  });

  test('calendar export: all-day events with DATE values and escaped summaries',
      () {
    final items = [
      {
        'uid': 'project-P1',
        'title': 'أ, ب; ج',
        'day': DateTime(2026, 11, 20),
        'days': 4,
        'kind': 'project'
      },
    ];
    final ics =
        ProjectSchedule.toIcs(items, now: DateTime.utc(2026, 11, 16, 6, 5, 4));
    expect(ics.startsWith('BEGIN:VCALENDAR'), isTrue);
    expect(ics.contains('UID:project-P1@smart-horizons'), isTrue);
    expect(ics.contains('DTSTAMP:20261116T060504Z'), isTrue);
    expect(ics.contains('DTSTART;VALUE=DATE:20261120'), isTrue);
    expect(ics.contains('DTEND;VALUE=DATE:20261121'), isTrue);
    expect(ics.contains(r'SUMMARY:مشروع: أ\, ب\; ج'), isTrue);
    expect(ics.endsWith('END:VCALENDAR'), isTrue);
  });

  test('calendar lines are folded at 75 octets', () {
    final long = 'a' * 200;
    final ics = ProjectSchedule.toIcs([
      {
        'uid': 'project-L',
        'title': long,
        'day': DateTime(2026, 11, 20),
        'days': 4,
        'kind': 'project'
      },
    ], now: DateTime.utc(2026, 11, 16));
    for (final line in ics.split('\r\n')) {
      expect(utf8.encode(line).length <= 75, isTrue, reason: line);
    }
    expect(ics.contains('\r\n '), isTrue);
  });

  test(
      'a milestone with an invalid date is ignored rather than breaking the list',
      () {
    final bad = [
      project('P9', 'سيئ', due: iso(2026, 11, 18), milestones: [
        {'id': 'x', 'title': 'تاريخ خاطئ', 'due': '2026-02-30', 'done': false},
      ])
    ];
    final items = ProjectSchedule.items(bad, const [], now: now);
    expect(items.map((i) => i['title']).toList(), ['سيئ']);
    expect(ProjectWorkflow.parseDate('2026-02-30'), isNull);
  });
}
