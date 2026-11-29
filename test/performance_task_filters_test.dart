import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  medianCases();
  // A task without a priority counts as normal.
  final plan = [
    {'priority': 'high', 'done': true},
    {'priority': 'low'},
    {'done': false},
  ];

  test('no filter keeps every task', () {
    expect(
        PerformanceIndicators.filterTasks(plan, priority: 'all', status: 'all')
            .length,
        3);
  });

  test(
      'priority filter matches the stored priority, and a missing one means normal',
      () {
    expect(
        PerformanceIndicators.filterTasks(plan, priority: 'high', status: 'all')
            .length,
        1);
    expect(
        PerformanceIndicators.filterTasks(plan,
            priority: 'normal', status: 'all'),
        [
          {'done': false}
        ]);
  });

  test('status filter separates done from open tasks', () {
    expect(
        PerformanceIndicators.filterTasks(plan,
            priority: 'all', status: 'done'),
        [
          {'priority': 'high', 'done': true}
        ]);
    expect(
        PerformanceIndicators.filterTasks(plan, priority: 'all', status: 'open')
            .length,
        2);
  });

  test('both filters combine', () {
    expect(
        PerformanceIndicators.filterTasks(plan,
            priority: 'low', status: 'done'),
        isEmpty);
  });
}

void medianCases() {
  test('median takes the middle value, or the mean of the two middle values',
      () {
    List<Map<String, dynamic>> rows(List<int> values) => [
          for (final v in values)
            {
              'percent': v,
              'completedAt': '2026-11-15T09:00:00',
              'grading': 'self'
            },
        ];
    final now = DateTime(2026, 11, 16, 12);
    expect(
        PerformanceIndicators.averagePercent(
            assessments: rows([40, 90, 70]), now: now, days: 7, median: true),
        70);
    expect(
        PerformanceIndicators.averagePercent(
            assessments: rows([40, 90, 70, 80]),
            now: now,
            days: 7,
            median: true),
        75);
    expect(
        PerformanceIndicators.averagePercent(
            assessments: rows([40, 90, 70]), now: now, days: 7),
        67);
  });
}
