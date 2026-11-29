import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_learning_evidence.dart';

void main() {
  final start = DateTime(2026, 1, 1, 8);
  final end = DateTime(2026, 1, 1, 12);
  test('Independent reference dataset has five known results', () {
    expect(PerformanceLearningEvidence.referenceChecks().values.every((v) => v),
        isTrue);
  });
  test('Invalid scores, out of window and unstructured subjects are ignored',
      () {
    final rows = [
      {
        'completedAt': start.toIso8601String(),
        'grading': 'objective_auto',
        'percent': 50,
        'bySubject': {'Math': 50, 'Other': 'bad'}
      },
      {
        'completedAt': end.add(const Duration(minutes: 1)).toIso8601String(),
        'grading': 'objective_auto',
        'percent': 90,
        'bySubject': {'Math': 90}
      },
    ];
    final subjects = PerformanceLearningEvidence.subjects(
        assessments: rows, start: start, end: end);
    expect(subjects.length, 1);
    expect(subjects.single['objectiveAverage'], 50.0);
    expect(subjects.single['enoughEvidence'], false);
  });
  test('Timeline end boundary is counted once', () {
    final rows = [
      {
        'completedAt': end.toIso8601String(),
        'grading': 'objective_auto',
        'percent': 100
      }
    ];
    final buckets = PerformanceLearningEvidence.timeline(
        assessments: rows, start: start, end: end);
    expect(buckets.last['objectiveCount'], 1);
    expect(buckets.take(7).every((r) => r['objectiveCount'] == 0), true);
  });
  test('CSV escapes spreadsheet formulas and retains reference results', () {
    final csv = PerformanceLearningEvidence.csv(
        start: start,
        end: end,
        filters: {'subject': '=danger'},
        subjects: [],
        timeline: [],
        reference: {'boundary': true});
    expect(csv, contains("'=danger"));
    expect(csv, contains('boundary'));
  });
  test('Invalid time window is rejected', () {
    expect(
        () => PerformanceLearningEvidence.timeline(
            assessments: [], start: end, end: start),
        throwsArgumentError);
  });
}
