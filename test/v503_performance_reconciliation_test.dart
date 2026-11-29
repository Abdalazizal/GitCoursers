import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_reconciliation.dart';

void main() {
  final start = DateTime(2026, 11, 10, 8);
  final end = DateTime(2026, 11, 10, 12);
  Map<String, dynamic> task(DateTime time) => {
        'id': 'task',
        'title': 'درس',
        'done': true,
        'date': '2026-11-10',
        'completedAt': time.toIso8601String(),
      };
  Map<String, dynamic> lesson(DateTime time) => {
        'id': 'lesson',
        'status': 2,
        'completedAt': time.toIso8601String(),
      };
  Map<String, dynamic> assessment(DateTime time, {Object? percent = 80}) => {
        'id': 'attempt',
        'grading': 'objective_auto',
        'percent': percent,
        'completedAt': time.toIso8601String(),
      };

  test('all seven independent checks agree for timestamped records', () {
    final report = PerformanceReconciliation.verify(
        tasks: [task(start), task(end)],
        lessons: [lesson(start)],
        assessments: [assessment(end)],
        start: start,
        end: end);
    expect(report['passed'], isTrue);
    expect((report['checks'] as Map).length, 7);
    expect((report['bucketTotals'] as Map)['tasks'], 2);
    expect(
        PerformanceReconciliation.csv(report), contains('tasks_vs_timeline'));
  });

  test('36 filter-like combinations preserve internal consistency', () {
    for (final taskCount in [0, 1, 2]) {
      for (final lessonCount in [0, 1, 2]) {
        for (final scoreCount in [0, 1, 2, 3]) {
          final report = PerformanceReconciliation.verify(
              tasks: List.generate(taskCount, (_) => task(start)),
              lessons: List.generate(lessonCount, (_) => lesson(end)),
              assessments: List.generate(scoreCount, (_) => assessment(start)),
              start: start,
              end: end);
          expect(report['passed'], isTrue,
              reason:
                  'tasks=$taskCount lessons=$lessonCount assessments=$scoreCount');
        }
      }
    }
  });

  test('invalid objective score remains accounted for without being accepted',
      () {
    final report = PerformanceReconciliation.verify(
        tasks: [],
        lessons: [],
        assessments: [assessment(end, percent: 150)],
        start: start,
        end: end);
    expect(report['passed'], isTrue);
    expect((report['counts'] as Map)['objective'], 1);
  });

  test('invalid window is rejected', () {
    expect(
        () => PerformanceReconciliation.verify(
            tasks: [], lessons: [], assessments: [], start: end, end: start),
        throwsArgumentError);
  });
}
