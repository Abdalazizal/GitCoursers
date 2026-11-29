import '../export/safe_csv.dart';
import 'performance_enterprise_snapshot.dart';
import 'performance_indicators.dart';
import 'performance_quality.dart';

/// Cross-checks independently calculated dashboard totals and timeline buckets.
/// A discrepancy is reported, never silently corrected or deleted.
class PerformanceReconciliation {
  static Map<String, dynamic> verify({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> lessons,
    required List<Map<String, dynamic>> assessments,
    required DateTime start,
    required DateTime end,
    int bucketCount = 8,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid time window');
    final duration = end.difference(start);
    final counts = PerformanceIndicators.countsForDuration(
        plan: tasks,
        progress: lessons,
        assessments: assessments,
        now: end,
        duration: duration);
    final evidence = PerformanceEnterpriseSnapshot.summarize(
        tasks: tasks,
        lessons: lessons,
        assessments: assessments,
        start: start,
        end: end);
    final quality = PerformanceQuality.summarize(
        plan: tasks,
        progress: lessons,
        assessments: assessments,
        start: start,
        end: end);
    final buckets = PerformanceEnterpriseSnapshot.buckets(
        tasks: tasks,
        lessons: lessons,
        assessments: assessments,
        start: start,
        end: end,
        count: bucketCount);
    final bucketTotals = <String, int>{
      for (final key in ['tasks', 'lessons', 'assessments'])
        key: buckets.fold<int>(0, (total, row) => total + (row[key] ?? 0)),
    };
    final checks = <String, bool>{
      'tasks_vs_timeline': counts['tasks'] == bucketTotals['tasks'],
      'lessons_vs_timeline': counts['lessons'] == bucketTotals['lessons'],
      'assessments_vs_timeline':
          counts['assessments'] == bucketTotals['assessments'],
      'tasks_vs_evidence': counts['tasks'] == evidence['timestampedTaskEvents'],
      'lessons_vs_evidence':
          counts['lessons'] == evidence['timestampedLessonEvents'],
      'lessons_vs_quality': counts['lessons'] == quality['lessonsCompleted'],
      'objective_vs_evidence': (evidence['validObjectiveAttempts'] ?? 0) +
              (evidence['invalidObjectiveScores'] ?? 0) ==
          counts['objective'],
    };
    final issues = <String>[
      for (final entry in checks.entries)
        if (!entry.value) entry.key,
    ];
    return {
      'passed': issues.isEmpty,
      'checks': checks,
      'issues': issues,
      'counts': counts,
      'bucketTotals': bucketTotals,
      'windowStart': start.toIso8601String(),
      'windowEnd': end.toIso8601String(),
    };
  }

  static String csv(Map<String, dynamic> report) {
    String cell(Object? input) => SafeCsv.cell(input);
    final checks = report['checks'] as Map<String, bool>;
    final rows = <List<Object?>>[
      ['category', 'name', 'value'],
      ['window', 'start', report['windowStart']],
      ['window', 'end', report['windowEnd']],
      ['result', 'passed', report['passed']],
      for (final item in checks.entries)
        ['check', item.key, item.value ? 'pass' : 'fail'],
    ];
    return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
