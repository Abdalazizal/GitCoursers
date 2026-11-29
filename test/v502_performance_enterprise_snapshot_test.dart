import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_enterprise_snapshot.dart';

void main() {
  final start = DateTime(2026, 11, 10);
  final end = DateTime(2026, 11, 11);
  test('separates low, high and invalid scores without inventing mastery', () {
    final result = PerformanceEnterpriseSnapshot.summarize(
        tasks: [],
        lessons: [],
        assessments: [
          {
            'grading': 'objective_auto',
            'percent': 40,
            'completedAt': '2026-11-10T01:00:00'
          },
          {
            'grading': 'objective_auto',
            'percent': 90,
            'completedAt': '2026-11-10T02:00:00'
          },
          {
            'grading': 'objective_auto',
            'percent': 140,
            'completedAt': '2026-11-10T03:00:00'
          },
          {
            'grading': 'self',
            'percent': 100,
            'completedAt': '2026-11-10T04:00:00'
          },
        ],
        start: start,
        end: end);
    expect(result['validObjectiveAttempts'], 2);
    expect(result['objectiveMedian'], 65);
    expect(result['lowScoreAttempts'], 1);
    expect(result['highScoreAttempts'], 1);
    expect(result['invalidObjectiveScores'], 1);
    expect(result['evidenceSufficientForTrend'], 0);
  });
  test('bucket boundary belongs to exactly one bucket', () {
    final rows = PerformanceEnterpriseSnapshot.buckets(tasks: [
      {'done': true, 'completedAt': '2026-11-10T12:00:00'},
      {'done': true, 'completedAt': '2026-11-11T00:00:00'},
    ], lessons: [], assessments: [], start: start, end: end, count: 2);
    expect(rows[0]['tasks'], 0);
    expect(rows[1]['tasks'], 2);
  });
  test('CSV exports all bucket categories and neutralizes formulas', () {
    final csv =
        PerformanceEnterpriseSnapshot.csv(start: start, end: end, filters: {
      'subject': '=HYPERLINK(1)'
    }, metrics: {
      'objectiveMedian': null
    }, timeline: [
      {'tasks': 2, 'lessons': 1, 'assessments': 0}
    ]);
    expect(csv, contains("'=HYPERLINK(1)"));
    expect(csv, contains('no_data'));
    expect(csv, contains('bucket_0'));
    expect(csv.startsWith('\uFEFF'), true);
  });
  test('invalid windows and bucket counts are rejected', () {
    expect(
        () => PerformanceEnterpriseSnapshot.summarize(
            tasks: [], lessons: [], assessments: [], start: end, end: start),
        throwsArgumentError);
    expect(
        () => PerformanceEnterpriseSnapshot.buckets(
            tasks: [],
            lessons: [],
            assessments: [],
            start: start,
            end: end,
            count: 0),
        throwsArgumentError);
  });
}
