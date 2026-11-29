import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_metrics_trends.dart';

void main() {
  final now = DateTime(2026, 11, 14, 12);
  final tasks = <Map<String, dynamic>>[
    {
      'id': 'a',
      'date': '2026-11-14',
      'done': true,
      'completedAt': '2026-11-14T10:00:00'
    },
    {
      'id': 'b',
      'date': '2026-11-07',
      'done': true,
      'completedAt': '2026-11-07T09:00:00'
    },
    {'id': 'c', 'date': '2026-11-14', 'done': false},
    {
      'id': 'd',
      'date': '2026-11-08',
      'done': true,
      'completedAt': '2030-01-01T00:00:00'
    },
    {'id': 'e', 'date': 'invalid', 'done': true, 'completedAt': 'invalid'},
  ];
  final tests = <Map<String, dynamic>>[
    {
      'bySubject': {
        'الرياضيات': {'total': 2, 'correct': 1}
      },
      'completedAt': '2026-11-13T07:00:00'
    },
    {
      'bySubject': {
        'الفيزياء': {'total': 3, 'correct': 1}
      },
      'completedAt': '2026-11-06T07:00:00'
    },
  ];
  test('window distinguishes due and actual completion counts', () {
    final current = HomeMetricsTrends.window(
        tasks: tasks, assessments: tests, now: now, days: 7);
    expect(current, {'due': 3, 'completed': 1, 'selfAssessments': 1});
    final previous = HomeMetricsTrends.window(
        tasks: tasks, assessments: tests, now: now, days: 7, previous: true);
    expect(previous, {'due': 1, 'completed': 1, 'selfAssessments': 1});
  });
  test('subject filter applies to self-assessment attempts only', () {
    final math = HomeMetricsTrends.window(
        tasks: tasks,
        assessments: tests,
        now: now,
        days: 30,
        subject: 'الرياضيات');
    expect(math['selfAssessments'], 1);
    expect(math['due'], 4); // a, b, c and d fall inside 16 Oct – 14 Nov
    expect(
        () => HomeMetricsTrends.window(
            tasks: tasks, assessments: tests, now: now, days: 31),
        throwsFormatException);
  });
}
