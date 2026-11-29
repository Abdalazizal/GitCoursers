import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  // 2026-11-16 is a Monday. Seven-day window: 10 to 16. Previous window: 3 to 9.
  final now = DateTime(2026, 11, 16, 12);
  final plan = <Map<String, dynamic>>[
    {'done': true, 'completedAt': '2026-11-16T09:00:00'},
    {'done': true, 'completedAt': '2026-11-10T08:00:00'},
    {'done': true, 'completedAt': '2026-11-09T08:00:00'},
    {'done': false, 'completedAt': '2026-11-11T08:00:00'},
    {'done': true, 'completedAt': '2026-11-02T08:00:00'},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'a', 'status': 2, 'completedAt': '2026-11-12T08:00:00'},
    {'id': 'b', 'status': 1, 'updatedAt': '2026-11-13T08:00:00'},
  ];
  final assessments = <Map<String, dynamic>>[
    {'completedAt': '2026-11-13T07:00:00', 'percent': 50},
    {'completedAt': '2026-11-05T07:00:00', 'percent': 80},
  ];

  test(
      'counts compare the current window with the previous window of the same length',
      () {
    final c = PerformanceIndicators.counts(
        plan: plan,
        progress: progress,
        assessments: assessments,
        now: now,
        days: 7);
    expect(c['tasks'], 2);
    expect(c['previousTasks'], 1);
    expect(c['lessons'], 1);
    expect(c['previousLessons'], 0);
    expect(c['assessments'], 1);
    expect(c['previousAssessments'], 1);
  });

  test(
      'average uses only assessments in the current window and is null when there are none',
      () {
    expect(
        PerformanceIndicators.averagePercent(
            assessments: assessments, now: now, days: 7),
        50);
    expect(
        PerformanceIndicators.averagePercent(
            assessments: const [], now: now, days: 7),
        isNull);
  });

  test(
      'daily tasks run oldest first and skip unfinished and out-of-window rows',
      () {
    expect(PerformanceIndicators.dailyTasks(plan, now: now, days: 7),
        [1, 0, 0, 0, 0, 0, 1]);
  });

  test('compare states the direction and the previous value', () {
    expect(PerformanceIndicators.compare(2, 1),
        'أعلى من الفترة السابقة بـ 1 (السابقة: 1)');
    expect(PerformanceIndicators.compare(1, 3),
        'أقل من الفترة السابقة بـ 2 (السابقة: 3)');
    expect(PerformanceIndicators.compare(2, 2), 'مساوٍ للفترة السابقة (2)');
  });
}
