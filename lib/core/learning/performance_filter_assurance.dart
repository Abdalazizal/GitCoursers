import '../export/safe_csv.dart';
import 'performance_quality.dart';
import 'performance_reconciliation.dart';

import '../errors/academy_error_text.dart';

/// Deterministic filter-matrix assurance over one immutable set of input records.
/// This is a runtime diagnostic, not a replacement for flutter test or device QA.
class PerformanceFilterAssurance {
  static const priorities = ['all', 'high', 'normal', 'low'];
  static const statuses = ['all', 'open', 'done'];
  static const sources = ['all', 'self', 'objective'];

  static Map<String, dynamic> inspect({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> nodes,
    required DateTime start,
    required DateTime end,
    String subject = 'all',
    String track = 'all',
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid time window');
    var checked = 0;
    final failures = <String>[];
    final details = <Map<String, dynamic>>[];
    for (final priority in priorities) {
      for (final status in statuses) {
        for (final source in sources) {
          final label = '$priority/$status/$source';
          try {
            final scoped = PerformanceQuality.filter(
                plan: plan,
                progress: progress,
                assessments: assessments,
                nodes: nodes,
                subject: subject,
                track: track,
                priority: priority,
                status: status,
                source: source);
            final tasks = scoped['plan']!;
            final lessons = scoped['progress']!;
            final attempts = scoped['assessments']!;
            final sourceValid = source == 'all' ||
                attempts.every((a) => source == 'objective'
                    ? a['grading'] == 'objective_auto'
                    : a['grading'] != 'objective_auto');
            final priorityValid = priority == 'all' ||
                tasks.every(
                    (t) => (t['priority']?.toString() ?? 'normal') == priority);
            final statusValid = status == 'all' ||
                tasks.every((t) =>
                    status == 'done' ? t['done'] == true : t['done'] != true);
            final report = PerformanceReconciliation.verify(
                tasks: tasks,
                lessons: lessons,
                assessments: attempts,
                start: start,
                end: end);
            final passed = sourceValid &&
                priorityValid &&
                statusValid &&
                report['passed'] == true;
            if (!passed) failures.add(label);
            details.add({
              'filters': label,
              'passed': passed,
              'tasks': tasks.length,
              'lessons': lessons.length,
              'assessments': attempts.length,
              'issues': [
                ...(report['issues'] as List),
                if (!sourceValid) 'source_filter',
                if (!priorityValid) 'priority_filter',
                if (!statusValid) 'status_filter'
              ].join(';')
            });
          } catch (e) {
            failures.add(label);
            details.add({
              'filters': label,
              'passed': false,
              'tasks': 0,
              'lessons': 0,
              'assessments': 0,
              'issues': 'calculation_error: ${describeError(e)}'
            });
          }
          checked++;
        }
      }
    }
    return {
      'checked': checked,
      'passed': checked - failures.length,
      'failed': failures.length,
      'failures': failures,
      'details': details,
      'start': start.toIso8601String(),
      'end': end.toIso8601String(),
      'subject': subject,
      'track': track
    };
  }

  static String csv(Map<String, dynamic> result) {
    String cell(Object? input) => SafeCsv.cell(input);
    final rows = <List<Object?>>[
      ['filters', 'passed', 'tasks', 'lessons', 'assessments', 'issues'],
      for (final r in result['details'] as List<Map<String, dynamic>>)
        [
          r['filters'],
          r['passed'],
          r['tasks'],
          r['lessons'],
          r['assessments'],
          r['issues']
        ],
    ];
    return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
