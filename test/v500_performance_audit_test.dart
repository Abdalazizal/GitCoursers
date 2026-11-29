import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_audit.dart';

void main() {
  final start = DateTime(2026, 11, 1);
  final end = DateTime(2026, 11, 10);
  test('detects duplicate identifiers, missing timestamps and invalid scores',
      () {
    final report = PerformanceAudit.inspect(start: start, end: end, tasks: [
      {'id': 'a', 'date': '2026-11-02', 'done': true},
      {'id': 'a', 'date': 'invalid', 'done': false},
    ], lessons: [
      {'nodeId': 'lesson1', 'status': 2, 'completedAt': 'invalid'},
    ], assessments: [
      {'id': 'test1', 'completedAt': '2026-11-03', 'percent': 105},
    ]);
    expect(report['duplicateIds'], 1);
    expect(report['invalidTaskDates'], 1);
    expect(report['completedWithoutTime'], 1);
    expect(report['invalidLessonTimes'], 1);
    expect(report['invalidAssessmentScores'], 1);
    expect(PerformanceAudit.issues(report), 5);
  });
  test('counts exact boundary timestamps and excludes outside events', () {
    final report = PerformanceAudit.inspect(
        start: start,
        end: end,
        tasks: const [],
        lessons: const [],
        assessments: [
          {'completedAt': '2026-11-01T00:00:00', 'percent': 90},
          {'completedAt': '2026-10-31T23:59:59', 'percent': 90},
          {'completedAt': '2026-11-10T00:00:00', 'percent': 90},
        ]);
    expect(report['eventsInsideWindow'], 2);
    expect(report['eventsOutsideWindow'], 1);
  });
  test('audit export is deterministic and includes BOM for Excel', () {
    final report = PerformanceAudit.inspect(
        start: start,
        end: end,
        tasks: const [],
        lessons: const [],
        assessments: const []);
    final csv = PerformanceAudit.csv(start: start, end: end, audit: report);
    expect(csv.startsWith('\uFEFFmetric,value'), true);
    expect(csv, contains('total_issues,0'));
  });
}
