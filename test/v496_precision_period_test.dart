import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  test('rolling window honors minute precision and previous equal interval',
      () {
    final now = DateTime(2026, 11, 19, 12);
    Map<String, dynamic> task(DateTime at) =>
        {'done': true, 'completedAt': at.toIso8601String()};
    final result = PerformanceIndicators.countsForDuration(
        plan: [
          task(now.subtract(const Duration(minutes: 29))),
          task(now.subtract(const Duration(minutes: 31)))
        ],
        progress: [],
        assessments: [],
        now: now,
        duration: const Duration(minutes: 30));
    expect(result['tasks'], 1);
    expect(result['previousTasks'], 1);
  });
  test('exact time average does not include older records', () {
    final now = DateTime(2026, 11, 19, 12);
    final average = PerformanceIndicators.averageForDuration(assessments: [
      {
        'percent': 90,
        'completedAt':
            now.subtract(const Duration(minutes: 10)).toIso8601String()
      },
      {
        'percent': 10,
        'completedAt': now.subtract(const Duration(hours: 2)).toIso8601String()
      },
    ], now: now, duration: const Duration(minutes: 30));
    expect(average, 90);
  });
}
