import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_comparison.dart';

void main() {
  test(
      'custom 90 minute window splits into 12 buckets and excludes outside records',
      () {
    final start = DateTime(2026, 11, 18, 10);
    final end = start.add(const Duration(minutes: 90));
    final values = PerformanceComparison.taskBuckets([
      {
        'done': true,
        'completedAt': start.add(const Duration(minutes: 15)).toIso8601String()
      },
      {'done': true, 'completedAt': end.toIso8601String()},
      {
        'done': true,
        'completedAt':
            start.subtract(const Duration(seconds: 1)).toIso8601String()
      },
      {'done': false, 'completedAt': end.toIso8601String()},
    ], start, end);
    expect(values.length, 12);
    expect(values.reduce((a, b) => a + b), 2);
    expect(values.last, 1);
  });

  test('CSV escapes quotes, commas and includes filters and exact window', () {
    final csv = PerformanceComparison.csv(
        start: '2026-11-18T10:00',
        end: '2026-11-18T11:30',
        subject: 'all',
        track: 'all',
        priority: 'high',
        status: 'done',
        source: 'self',
        rows: [
          {
            'group': 'subject',
            'name': 'رياضيات, "متقدمة"',
            'lessons': 2,
            'assessments': 3,
            'previousLessons': 1,
            'previousAssessments': 0
          },
        ]);
    expect(csv, contains('"رياضيات, ""متقدمة"""'));
    expect(csv, contains('"high","done","self"'));
  });
}
