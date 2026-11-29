import '../export/safe_csv.dart';

/// Single-window, filter-scoped evidence snapshot. Never mutates source records.
/// These are descriptive indicators, not proof of student mastery.
class PerformanceEnterpriseSnapshot {
  static DateTime? _at(Object? raw) =>
      DateTime.tryParse(raw?.toString() ?? '')?.toLocal();
  static bool _within(Object? raw, DateTime start, DateTime end) {
    final at = _at(raw);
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
    final objective = assessments
        .where((r) =>
            r['grading'] == 'objective_auto' &&
            _within(r['completedAt'], start, end) &&
            r['percent'] is num &&
            (r['percent'] as num) >= 0 &&
            (r['percent'] as num) <= 100)
        .toList();
    final weak = objective.where((r) => (r['percent'] as num) < 60).length;
    final strong = objective.where((r) => (r['percent'] as num) >= 80).length;
    final validTaskEvents = tasks
        .where(
            (r) => r['done'] == true && _within(r['completedAt'], start, end))
        .length;
    final validLessonEvents = lessons
        .where((r) => r['status'] == 2 && _within(r['completedAt'], start, end))
        .length;
    final invalidObjective = assessments
        .where((r) =>
            r['grading'] == 'objective_auto' &&
            _within(r['completedAt'], start, end) &&
            (r['percent'] is! num ||
                (r['percent'] as num) < 0 ||
                (r['percent'] as num) > 100))
        .length;
    final scores =
        objective.map((r) => (r['percent'] as num).toDouble()).toList()..sort();
    int? median;
    if (scores.isNotEmpty) {
      final middle = scores.length ~/ 2;
      median = (scores.length.isOdd
              ? scores[middle]
              : (scores[middle - 1] + scores[middle]) / 2)
          .round();
    }
    return {
      'validObjectiveAttempts': objective.length,
      'lowScoreAttempts': weak,
      'highScoreAttempts': strong,
      'objectiveMedian': median,
      'lowScoreShare':
          objective.isEmpty ? null : (weak * 100 / objective.length).round(),
      'highScoreShare':
          objective.isEmpty ? null : (strong * 100 / objective.length).round(),
      'invalidObjectiveScores': invalidObjective,
      'timestampedTaskEvents': validTaskEvents,
      'timestampedLessonEvents': validLessonEvents,
      'totalVerifiedTimestamps':
          validTaskEvents + validLessonEvents + objective.length,
      'evidenceSufficientForTrend': objective.length >= 4 ? 1 : 0,
    };
  }

  /// Disjoint half-open buckets except the final bucket, which includes end.
  static List<Map<String, int>> buckets({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> lessons,
    required List<Map<String, dynamic>> assessments,
    required DateTime start,
    required DateTime end,
    int count = 8,
  }) {
    if (!end.isAfter(start) || count < 1 || count > 48) {
      throw ArgumentError('Invalid buckets');
    }
    final span = end.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
    final rows = List.generate(
        count, (_) => {'tasks': 0, 'lessons': 0, 'assessments': 0});
    void add(List<Map<String, dynamic>> data, String key,
        bool Function(Map<String, dynamic>) valid) {
      for (final row in data) {
        if (!valid(row)) continue;
        final at = _at(row['completedAt']);
        if (at == null || at.isBefore(start) || at.isAfter(end)) continue;
        final offset = at.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
        final index = offset == span ? count - 1 : (offset * count ~/ span);
        rows[index][key] = rows[index][key]! + 1;
      }
    }

    add(tasks, 'tasks', (r) => r['done'] == true);
    add(lessons, 'lessons', (r) => r['status'] == 2);
    add(assessments, 'assessments', (_) => true);
    return rows;
  }

  static String csv(
      {required DateTime start,
      required DateTime end,
      required Map<String, String> filters,
      required Map<String, int?> metrics,
      required List<Map<String, int>> timeline}) {
    String q(Object? raw) => SafeCsv.cell(raw);
    final rows = <List<Object?>>[
      ['type', 'key', 'value'],
      ['window', 'start', start.toIso8601String()],
      ['window', 'end', end.toIso8601String()],
      for (final e in filters.entries) ['filter', e.key, e.value],
      for (final e in metrics.entries) ['metric', e.key, e.value ?? 'no_data'],
      for (var i = 0; i < timeline.length; i++)
        for (final e in timeline[i].entries) ['bucket_$i', e.key, e.value],
    ];
    return '\uFEFF${rows.map((r) => r.map(q).join(',')).join('\r\n')}\r\n';
  }
}
