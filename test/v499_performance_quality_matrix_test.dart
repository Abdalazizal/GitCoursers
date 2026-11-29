import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_quality.dart';

void main() {
  final start = DateTime(2026, 11, 10);
  final end = DateTime(2026, 11, 15, 23, 59);
  final tasks = <Map<String, dynamic>>[
    {
      'date': '2026-11-11',
      'priority': 'high',
      'done': true,
      'completedAt': '2026-11-11T12:00:00'
    },
    {'date': '2026-11-12', 'priority': 'high', 'done': false},
    {
      'date': '2026-11-13',
      'priority': 'low',
      'done': true,
      'completedAt': '2026-11-14T12:00:00'
    },
    {'date': '2026-11-14', 'priority': 'normal', 'done': true},
  ];
  final assessments = <Map<String, dynamic>>[
    {
      'grading': 'objective_auto',
      'percent': 90,
      'completedAt': '2026-11-11T12:00:00'
    },
    {'grading': 'self', 'percent': 50, 'completedAt': '2026-11-12T12:00:00'},
    {
      'grading': 'objective_auto',
      'percent': 200,
      'completedAt': '2026-11-13T12:00:00'
    },
  ];
  test(
      'quality keeps objective and self reports distinct and identifies incomplete timestamps',
      () {
    final q = PerformanceQuality.summarize(
        plan: tasks,
        progress: const [],
        assessments: assessments,
        start: start,
        end: end);
    expect(q['objectiveAverage'], 90);
    expect(q['selfAverage'], 50);
    expect(q['scheduledTasks'], 4);
    expect(q['scheduledCompleted'], 3);
    expect(q['completionRate'], 75);
    expect(q['onTimeTasks'], 1);
    expect(q['overdueOpen'], 1);
    expect(q['completedMissingTime'], 1);
  });
  test('filter combinations preserve only relevant records', () {
    for (final priority in ['all', 'high', 'normal', 'low']) {
      for (final status in ['all', 'open', 'done']) {
        for (final source in ['all', 'self', 'objective']) {
          final scoped = PerformanceQuality.filter(
              plan: tasks,
              progress: const [],
              assessments: assessments,
              nodes: const [],
              subject: 'all',
              track: 'all',
              priority: priority,
              status: status,
              source: source);
          expect(
              scoped['plan']!.every((t) =>
                  (priority == 'all' || t['priority'] == priority) &&
                  (status == 'all' ||
                      (t['done'] == true) == (status == 'done'))),
              isTrue);
          expect(
              scoped['assessments']!.every((a) =>
                  source == 'all' ||
                  (a['grading'] == 'objective_auto') ==
                      (source == 'objective')),
              isTrue);
        }
      }
    }
  });
  test('subject selection excludes tasks without subject metadata', () {
    final scoped = PerformanceQuality.filter(
        plan: tasks,
        progress: const [],
        assessments: assessments,
        nodes: const [],
        subject: 'Physics',
        track: 'all',
        priority: 'all',
        status: 'all',
        source: 'all');
    expect(scoped['plan'], isEmpty);
  });
  test('invalid window is rejected', () {
    expect(
        () => PerformanceQuality.summarize(
            plan: tasks,
            progress: const [],
            assessments: assessments,
            start: end,
            end: start),
        throwsArgumentError);
  });
}
