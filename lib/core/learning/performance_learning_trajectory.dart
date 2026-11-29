import '../export/safe_csv.dart';

/// Explainable learning activity trends, calculated only from timestamped records.
/// A streak describes recorded activity, not attendance or verified mastery.
class PerformanceLearningTrajectory {
  static DateTime? _time(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '')?.toLocal();

  static bool _inside(Object? value, DateTime start, DateTime end) {
    final at = _time(value);
    return at != null && !at.isBefore(start) && !at.isAfter(end);
  }

  static Map<String, int?> summarize({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> lessons,
    required List<Map<String, dynamic>> assessments,
    required DateTime start,
    required DateTime end,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid window');
    final timestamps = <DateTime>[];
    void collect(List<Map<String, dynamic>> records,
        bool Function(Map<String, dynamic>) valid) {
      for (final row in records) {
        if (!valid(row)) continue;
        final at = _time(row['completedAt']);
        if (at != null && !at.isBefore(start) && !at.isAfter(end)) {
          timestamps.add(at);
        }
      }
    }

    collect(tasks, (r) => r['done'] == true);
    collect(lessons, (r) => r['status'] == 2);
    collect(assessments, (_) => true);
    final activeDays = <String>{
      for (final at in timestamps) '${at.year}-${at.month}-${at.day}'
    };
    // Days covered by the selected window, not an assumed 7/30-day preset.
    final first = DateTime(start.year, start.month, start.day);
    final last = DateTime(end.year, end.month, end.day);
    final calendarDays = last.difference(first).inDays + 1;
    int streak = 0;
    for (var day = last;
        !day.isBefore(first);
        day = day.subtract(const Duration(days: 1))) {
      if (!activeDays.contains('${day.year}-${day.month}-${day.day}')) break;
      streak++;
    }
    final objective = <Map<String, dynamic>>[
      for (final row in assessments)
        if (row['grading'] == 'objective_auto' &&
            _inside(row['completedAt'], start, end) &&
            row['percent'] is num &&
            (row['percent'] as num) >= 0 &&
            (row['percent'] as num) <= 100)
          row,
    ]..sort(
        (a, b) => _time(a['completedAt'])!.compareTo(_time(b['completedAt'])!));
    int? improvement;
    if (objective.length >= 4) {
      final half = objective.length ~/ 2;
      double mean(Iterable<Map<String, dynamic>> rows) {
        final list = rows.toList();
        return list.fold<double>(
                0, (s, r) => s + (r['percent'] as num).toDouble()) /
            list.length;
      }

      improvement =
          (mean(objective.skip(half)) - mean(objective.take(half))).round();
    }
    return {
      'activityEvents': timestamps.length,
      'activeDays': activeDays.length,
      'calendarDays': calendarDays,
      'activityCoveragePercent':
          (100 * activeDays.length / calendarDays).round(),
      'endingStreakDays': streak,
      'objectiveSamples': objective.length,
      'objectiveChangePoints': improvement,
    };
  }

  static String csv(
      {required DateTime start,
      required DateTime end,
      required Map<String, int?> metrics,
      required Map<String, String> filters}) {
    String quote(Object? v) => SafeCsv.cell(v);
    final lines = <String>[
      '"type","key","value"',
      [quote('window'), quote('start'), quote(start.toIso8601String())]
          .join(','),
      [quote('window'), quote('end'), quote(end.toIso8601String())].join(',')
    ];
    for (final entry in filters.entries) {
      lines.add(
          [quote('filter'), quote(entry.key), quote(entry.value)].join(','));
    }
    for (final entry in metrics.entries) {
      lines.add([
        quote('metric'),
        quote(entry.key),
        quote(entry.value ?? 'no_data')
      ].join(','));
    }
    return '\uFEFF${lines.join('\r\n')}\r\n';
  }
}
