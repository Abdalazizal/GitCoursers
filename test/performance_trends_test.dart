import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_trends.dart';

void main() {
  final rows = <Map<String, dynamic>>[
    {
      'completedAt': '2026-11-01T10:00:00',
      'percent': 50,
      'bySubject': {
        'رياضيات': {'correct': 1, 'total': 2}
      }
    },
    {
      'completedAt': '2026-11-03T10:00:00',
      'percent': 100,
      'bySubject': {
        'رياضيات': {'correct': 4, 'total': 4}
      }
    },
    {'completedAt': '2026-10-01T10:00:00', 'percent': 0},
  ];
  test('filters assessments by period', () {
    final result = PerformanceTrends.within(
        rows, DateTime(2026, 11, 1), DateTime(2026, 11, 30));
    expect(result.length, 2);
    expect(PerformanceTrends.average(result), 75);
    expect(
        PerformanceTrends.subjects(result)['رياضيات'], closeTo(83.333, 0.01));
  });
  test('empty periods have no fabricated average', () {
    expect(PerformanceTrends.average([]), isNull);
    expect(
        PerformanceTrends.buckets([], DateTime(2026, 11, 13), monthly: true)
            .length,
        6);
  });
}
