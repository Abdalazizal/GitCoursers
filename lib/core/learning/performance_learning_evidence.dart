import '../export/safe_csv.dart';

/// Evidence-oriented learning analysis. It never infers mastery from activity alone.
/// All time windows are inclusive and all calculations use the supplied scoped rows.
class PerformanceLearningEvidence {
  static DateTime? _time(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  static bool _inside(Object? value, DateTime start, DateTime end) {
    final t = _time(value);
    return t != null && !t.isBefore(start) && !t.isAfter(end);
  }

  static num? _score(Object? value) {
    if (value is num && value.isFinite && value >= 0 && value <= 100) {
      return value;
    }
    return null;
  }

  /// Each subject is evidence-labelled, with objective and self-reported scores separated.
  /// bySubject is read only when it contains numeric scores; unstructured values are not guessed.
  static List<Map<String, dynamic>> subjects({
    required List<Map<String, dynamic>> assessments,
    required DateTime start,
    required DateTime end,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid window');
    final grouped = <String, List<Map<String, dynamic>>>{};
    for (final row in assessments) {
      if (!_inside(row['completedAt'], start, end)) continue;
      final bySubject = row['bySubject'];
      if (bySubject is! Map) continue;
      for (final entry in bySubject.entries) {
        final name = entry.key.toString().trim();
        if (name.isEmpty) continue;
        final score = _score(entry.value);
        if (score == null) continue;
        grouped.putIfAbsent(name, () => []).add({
          'score': score.toDouble(),
          'objective': row['grading'] == 'objective_auto',
          'at': _time(row['completedAt'])!,
        });
      }
    }
    final output = <Map<String, dynamic>>[];
    for (final entry in grouped.entries) {
      final rows = entry.value
        ..sort((a, b) => (a['at'] as DateTime).compareTo(b['at'] as DateTime));
      final objective = rows.where((r) => r['objective'] == true).toList();
      final self = rows.where((r) => r['objective'] != true).toList();
      double? average(List<Map<String, dynamic>> items) => items.isEmpty
          ? null
          : items.fold<double>(0, (sum, r) => sum + (r['score'] as double)) /
              items.length;
      double? delta;
      if (objective.length >= 4) {
        final middle = objective.length ~/ 2;
        delta = average(objective.sublist(middle))! -
            average(objective.sublist(0, middle))!;
      }
      output.add({
        'subject': entry.key,
        'objectiveCount': objective.length,
        'selfCount': self.length,
        'objectiveAverage': average(objective),
        'selfAverage': average(self),
        'objectiveChangePoints': delta,
        'enoughEvidence': objective.length >= 4,
        'lowObjectiveCount':
            objective.where((r) => (r['score'] as double) < 60).length,
      });
    }
    output.sort(
        (a, b) => (a['subject'] as String).compareTo(b['subject'] as String));
    return output;
  }

  /// Time-series with exact, non-overlapping buckets; the last bucket includes end.
  static List<Map<String, dynamic>> timeline({
    required List<Map<String, dynamic>> assessments,
    required DateTime start,
    required DateTime end,
    int buckets = 8,
  }) {
    if (!end.isAfter(start) || buckets < 1 || buckets > 48) {
      throw ArgumentError('Invalid timeline');
    }
    final span = end.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
    final result = List.generate(
        buckets,
        (i) => <String, dynamic>{
              'bucket': i + 1,
              'objectiveCount': 0,
              'selfCount': 0,
              'objectiveSum': 0.0,
              'selfSum': 0.0,
            });
    for (final row in assessments) {
      if (!_inside(row['completedAt'], start, end)) continue;
      final score = _score(row['percent']);
      if (score == null) continue;
      final elapsed = _time(row['completedAt'])!.microsecondsSinceEpoch -
          start.microsecondsSinceEpoch;
      final index = ((elapsed * buckets) ~/ span).clamp(0, buckets - 1).toInt();
      final objective = row['grading'] == 'objective_auto';
      final count = objective ? 'objectiveCount' : 'selfCount';
      final sum = objective ? 'objectiveSum' : 'selfSum';
      result[index][count] = (result[index][count] as int) + 1;
      result[index][sum] = (result[index][sum] as double) + score.toDouble();
    }
    return result
        .map((r) => <String, dynamic>{
              'bucket': r['bucket'],
              'objectiveCount': r['objectiveCount'],
              'selfCount': r['selfCount'],
              'objectiveAverage': r['objectiveCount'] == 0
                  ? null
                  : (r['objectiveSum'] as double) /
                      (r['objectiveCount'] as int),
              'selfAverage': r['selfCount'] == 0
                  ? null
                  : (r['selfSum'] as double) / (r['selfCount'] as int),
            })
        .toList();
  }

  /// Reproducible reference checks, independent of other analytics engines.
  static Map<String, bool> referenceChecks() {
    final start = DateTime(2026, 1, 1, 8);
    final end = DateTime(2026, 1, 1, 12);
    final sample = <Map<String, dynamic>>[
      {
        'completedAt': start.toIso8601String(),
        'grading': 'objective_auto',
        'percent': 20,
        'bySubject': {'Math': 20}
      },
      {
        'completedAt': start.add(const Duration(hours: 1)).toIso8601String(),
        'grading': 'objective_auto',
        'percent': 40,
        'bySubject': {'Math': 40}
      },
      {
        'completedAt': start.add(const Duration(hours: 2)).toIso8601String(),
        'grading': 'objective_auto',
        'percent': 60,
        'bySubject': {'Math': 60}
      },
      {
        'completedAt': end.toIso8601String(),
        'grading': 'objective_auto',
        'percent': 80,
        'bySubject': {'Math': 80}
      },
      {
        'completedAt': end.add(const Duration(minutes: 1)).toIso8601String(),
        'grading': 'objective_auto',
        'percent': 100
      },
    ];
    final summary =
        subjects(assessments: sample, start: start, end: end).single;
    final buckets =
        timeline(assessments: sample, start: start, end: end, buckets: 4);
    return {
      'boundary_exclusion':
          buckets.fold<int>(0, (n, b) => n + (b['objectiveCount'] as int)) == 4,
      'objective_average': summary['objectiveAverage'] == 50.0,
      'objective_change': summary['objectiveChangePoints'] == 40.0,
      'minimum_evidence': summary['enoughEvidence'] == true,
      'end_inclusive': buckets.last['objectiveCount'] == 1,
    };
  }

  static String csv(
      {required DateTime start,
      required DateTime end,
      required Map<String, String> filters,
      required List<Map<String, dynamic>> subjects,
      required List<Map<String, dynamic>> timeline,
      required Map<String, bool> reference}) {
    String cell(Object? value) => SafeCsv.cell(value);
    final rows = <List<Object?>>[
      ['section', 'name', 'metric', 'value'],
      ['metadata', 'window', 'start', start.toIso8601String()],
      ['metadata', 'window', 'end', end.toIso8601String()],
      for (final f in filters.entries) ['filter', f.key, 'value', f.value],
      for (final s in subjects)
        for (final key in [
          'objectiveCount',
          'selfCount',
          'objectiveAverage',
          'selfAverage',
          'objectiveChangePoints',
          'enoughEvidence',
          'lowObjectiveCount'
        ])
          ['subject', s['subject'], key, s[key]],
      for (final b in timeline)
        for (final key in [
          'objectiveCount',
          'selfCount',
          'objectiveAverage',
          'selfAverage'
        ])
          ['timeline', b['bucket'], key, b[key]],
      for (final r in reference.entries)
        ['reference', r.key, 'passed', r.value],
    ];
    return '\uFEFF${rows.map((row) => row.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
