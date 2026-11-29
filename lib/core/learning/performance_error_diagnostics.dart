/// Evidence-bound error patterns; never claims to diagnose a learner's cause.
class PerformanceErrorDiagnostics {
  static Map<String, dynamic> analyze({
    required List<Map<String, dynamic>> attempts,
    required Map<String, dynamic> integrity,
    required DateTime start,
    required DateTime end,
    String track = 'all',
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid time window');
    final status = <String, String>{};
    for (final row in (integrity['rows'] as List? ?? const [])) {
      if (row is! Map) continue;
      final key = '${row['attemptId']}\u0000${row['questionId']}';
      final value = row['status']?.toString() ?? '';
      // An unresolved relationship always takes precedence.
      if (status[key] != 'linked') status[key] = value;
    }
    final seen = <String>{};
    final errors = <String, Map<String, dynamic>>{};
    var verified = 0, unresolved = 0, malformed = 0;
    for (final attempt in attempts) {
      if (attempt['grading'] != 'objective_auto') continue;
      if (track != 'all' && attempt['trackId']?.toString() != track) continue;
      final at = DateTime.tryParse(attempt['completedAt']?.toString() ?? '')
          ?.toLocal();
      if (at == null || at.isBefore(start) || at.isAfter(end)) continue;
      final id = attempt['id']?.toString().trim() ?? '';
      if (id.isEmpty || !seen.add(id)) {
        malformed++;
        continue;
      }
      final evidence = attempt['questionEvidence'];
      if (evidence is! List) {
        malformed++;
        continue;
      }
      for (final item in evidence) {
        if (item is! Map || item['correct'] is! bool) {
          malformed++;
          continue;
        }
        final q = item['questionId']?.toString().trim() ?? '';
        final skill = item['skillId']?.toString().trim() ?? '';
        if (q.isEmpty || skill.isEmpty) {
          malformed++;
          continue;
        }
        if (status['$id\u0000$q'] != 'linked') {
          unresolved++;
          continue;
        }
        verified++;
        final key = '$skill\u0000$q';
        final row = errors.putIfAbsent(
            key,
            () => <String, dynamic>{
                  'skillId': skill,
                  'questionId': q,
                  'answers': 0,
                  'incorrect': 0,
                  'firstAt': at,
                  'lastAt': at,
                });
        row['answers'] = (row['answers'] as int) + 1;
        if (item['correct'] == false) {
          row['incorrect'] = (row['incorrect'] as int) + 1;
        }
        if (at.isBefore(row['firstAt'] as DateTime)) row['firstAt'] = at;
        if (at.isAfter(row['lastAt'] as DateTime)) row['lastAt'] = at;
      }
    }
    final repeated = errors.values
        .where((r) => (r['incorrect'] as int) >= 2)
        .toList()
      ..sort(
          (a, b) => (b['incorrect'] as int).compareTo(a['incorrect'] as int));
    return <String, dynamic>{
      'verifiedAnswers': verified,
      'unresolvedAnswers': unresolved,
      'malformedEvidence': malformed,
      'repeatedErrors': repeated,
      'limitations':
          'Repeated incorrect answers identify review candidates, not root causes. '
              'Only evidence linked to the current question bank and curriculum is included.',
    };
  }
}
