import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_learning_trajectory.dart';

void main() {
  final start = DateTime(2026, 11, 10);
  final end = DateTime(2026, 11, 13, 23, 59);

  test('counts only valid completed events and distinct activity days', () {
    final result = PerformanceLearningTrajectory.summarize(
      tasks: [
        {'done': true, 'completedAt': '2026-11-11T10:00:00'},
        {'done': false, 'completedAt': '2026-11-12T10:00:00'},
        {'done': true, 'completedAt': 'broken'},
      ],
      lessons: [
        {'status': 2, 'completedAt': '2026-11-11T12:00:00'}
      ],
      assessments: [
        {'completedAt': '2026-11-13T12:00:00', 'grading': 'self'}
      ],
      start: start,
      end: end,
    );
    expect(result['activityEvents'], 3);
    expect(result['activeDays'], 2);
    expect(result['calendarDays'], 4);
    expect(result['endingStreakDays'], 1);
    expect(result['objectiveChangePoints'], isNull);
  });

  test('objective score change requires four valid samples', () {
    final rows = [20, 40, 60, 80]
        .asMap()
        .entries
        .map((e) => {
              'grading': 'objective_auto',
              'percent': e.value,
              'completedAt': '2026-11-${10 + e.key}T09:00:00',
            })
        .toList();
    final result = PerformanceLearningTrajectory.summarize(
        tasks: [], lessons: [], assessments: rows, start: start, end: end);
    expect(result['objectiveSamples'], 4);
    expect(result['objectiveChangePoints'], 40);
  });

  test('CSV escapes untrusted filters and contains window and metrics', () {
    final csv = PerformanceLearningTrajectory.csv(
        start: start,
        end: end,
        metrics: {'activeDays': 2, 'objectiveChangePoints': null},
        filters: {'subject': '=SUM(1,1)', 'track': 'A,"B"'});
    expect(csv, contains("'=SUM(1,1)"));
    expect(csv, contains('A,""B""'));
    expect(csv, contains('no_data'));
    expect(csv.startsWith('\uFEFF'), isTrue);
  });

  test('invalid window is rejected', () {
    expect(
        () => PerformanceLearningTrajectory.summarize(
            tasks: [], lessons: [], assessments: [], start: end, end: start),
        throwsArgumentError);
  });
}
