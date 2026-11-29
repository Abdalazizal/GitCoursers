import '../export/safe_csv.dart';
import 'performance_indicators.dart';

/// Auditable comparisons built from the same scoped records as the main indicators.
class PerformanceComparison {
  static List<int> taskBuckets(
      List<Map<String, dynamic>> plan, DateTime start, DateTime end,
      {int buckets = 12}) {
    if (!end.isAfter(start) || buckets < 1) return [];
    final counts = List<int>.filled(buckets, 0);
    final span = end.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
    for (final task in plan) {
      if (task['done'] != true) continue;
      final at =
          DateTime.tryParse(task['completedAt']?.toString() ?? '')?.toLocal();
      if (at == null || at.isBefore(start) || at.isAfter(end)) continue;
      final elapsed = at.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
      final index = ((elapsed * buckets) ~/ span).clamp(0, buckets - 1).toInt();
      counts[index]++;
    }
    return counts;
  }

  static List<Map<String, dynamic>> compareSubjects({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required DateTime end,
    required Duration duration,
    String track = 'all',
  }) {
    final names =
        PerformanceIndicators.subjects(nodes: nodes, assessments: assessments);
    final rows = <Map<String, dynamic>>[];
    for (final name in names) {
      final scoped = PerformanceIndicators.scoped(
          plan: const [],
          progress: progress,
          assessments: assessments,
          nodes: nodes,
          subject: name,
          track: track);
      final counts = PerformanceIndicators.countsForDuration(
          plan: const [],
          progress: scoped['progress']!,
          assessments: scoped['assessments']!,
          now: end,
          duration: duration);
      rows.add({
        'name': name,
        'lessons': counts['lessons']!,
        'assessments': counts['assessments']!,
        'previousLessons': counts['previousLessons']!,
        'previousAssessments': counts['previousAssessments']!
      });
    }
    return rows;
  }

  static List<Map<String, dynamic>> compareTracks({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required DateTime end,
    required Duration duration,
    String subject = 'all',
  }) {
    final rows = <Map<String, dynamic>>[];
    for (final name in PerformanceIndicators.tracks(nodes)) {
      final scoped = PerformanceIndicators.scoped(
          plan: const [],
          progress: progress,
          assessments: assessments,
          nodes: nodes,
          subject: subject,
          track: name);
      final counts = PerformanceIndicators.countsForDuration(
          plan: const [],
          progress: scoped['progress']!,
          assessments: scoped['assessments']!,
          now: end,
          duration: duration);
      rows.add({
        'name': name,
        'lessons': counts['lessons']!,
        'assessments': counts['assessments']!,
        'previousLessons': counts['previousLessons']!,
        'previousAssessments': counts['previousAssessments']!
      });
    }
    return rows;
  }

  static String csv(
      {required String start,
      required String end,
      required String subject,
      required String track,
      required String priority,
      required String status,
      required String source,
      required List<Map<String, dynamic>> rows}) {
    String cell(Object? value) => SafeCsv.cell(value);
    final output = <String>[
      '"window_start","window_end","subject_filter","track_filter","priority_filter","status_filter","source_filter","group","name","lessons","assessments","previous_lessons","previous_assessments"',
    ];
    for (final row in rows) {
      output.add([
        start,
        end,
        subject,
        track,
        priority,
        status,
        source,
        row['group'],
        row['name'],
        row['lessons'],
        row['assessments'],
        row['previousLessons'],
        row['previousAssessments']
      ].map(cell).join(','));
    }
    return '\uFEFF${output.join('\r\n')}\r\n';
  }
}
