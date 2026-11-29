import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_filter_assurance.dart';

void main() {
  final start = DateTime(2026, 11, 10, 8);
  final end = DateTime(2026, 11, 10, 12);
  final stamp = DateTime(2026, 11, 10, 9).toIso8601String();
  test('36 actual combinations run on mixed data without mismatches', () {
    final result = PerformanceFilterAssurance.inspect(plan: [
      {
        'id': 't1',
        'priority': 'high',
        'done': true,
        'date': '2026-11-10',
        'completedAt': stamp
      },
      {'id': 't2', 'priority': 'low', 'done': false, 'date': '2026-11-10'},
      {'id': 't3', 'done': true, 'date': '2026-11-10', 'completedAt': stamp},
    ], progress: [
      {'id': 'l1', 'status': 2, 'completedAt': stamp}
    ], assessments: [
      {
        'id': 'a1',
        'grading': 'objective_auto',
        'percent': 85,
        'completedAt': stamp
      },
      {'id': 'a2', 'grading': 'self', 'percent': 70, 'completedAt': stamp},
    ], nodes: [], start: start, end: end);
    expect(result['checked'], 36);
    expect(result['failed'], 0);
    expect((result['details'] as List).length, 36);
    expect(PerformanceFilterAssurance.csv(result),
        contains('high/done/objective'));
  });

  test('selected subject excludes unclassified tasks', () {
    final result = PerformanceFilterAssurance.inspect(
        plan: [
          {'id': 't1', 'priority': 'high', 'done': true, 'completedAt': stamp}
        ],
        progress: [],
        assessments: [],
        nodes: [],
        start: start,
        end: end,
        subject: 'Math');
    expect(result['failed'], 0);
    expect(
        (result['details'] as List<Map<String, dynamic>>)
            .every((r) => r['tasks'] == 0),
        isTrue);
  });

  test('invalid range is rejected', () {
    expect(
        () => PerformanceFilterAssurance.inspect(
            plan: [],
            progress: [],
            assessments: [],
            nodes: [],
            start: end,
            end: start),
        throwsArgumentError);
  });
}
