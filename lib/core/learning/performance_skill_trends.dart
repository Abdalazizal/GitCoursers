/// Time-bucketed objective answer accuracy. Only timestamped, explicit skill IDs.
class PerformanceSkillTrends {
  static List<Map<String, dynamic>> buckets({
    required List<Map<String, dynamic>> attempts,
    required DateTime start,
    required DateTime end,
    String? skillId,
    String track = 'all',
    int count = 8,
  }) {
    if (!end.isAfter(start) || count < 1 || count > 48) {
      throw ArgumentError('Invalid window or count');
    }
    final rows = List.generate(
        count,
        (i) => <String, dynamic>{
              'index': i,
              'correct': 0,
              'incorrect': 0,
              'answers': 0,
              'accuracy': null,
              'events': <Map<String, dynamic>>[],
            });
    final seen = <String>{};
    final span = end.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
    for (final attempt in attempts) {
      if (attempt['grading'] != 'objective_auto') continue;
      if (track != 'all' && attempt['trackId']?.toString() != track) continue;
      final at = DateTime.tryParse(attempt['completedAt']?.toString() ?? '')
          ?.toLocal();
      if (at == null || at.isBefore(start) || at.isAfter(end)) continue;
      final id = attempt['id']?.toString() ?? '';
      if (id.isNotEmpty && !seen.add(id)) continue;
      final raw = attempt['questionEvidence'];
      if (raw is! List) continue;
      final offset = at.microsecondsSinceEpoch - start.microsecondsSinceEpoch;
      final index = offset == span
          ? count - 1
          : (offset * count ~/ span).clamp(0, count - 1).toInt();
      final row = rows[index];
      for (final e in raw) {
        if (e is! Map ||
            e['correct'] is! bool ||
            (e['questionId']?.toString().trim() ?? '').isEmpty) {
          continue;
        }
        final skill = e['skillId']?.toString().trim() ?? '';
        if (skill.isEmpty || (skillId != null && skill != skillId)) continue;
        (row['events'] as List<Map<String, dynamic>>).add(<String, dynamic>{
          'attemptId': id,
          'questionId': e['questionId'].toString(),
          'skillId': skill,
          'correct': e['correct'],
          'completedAt': at.toIso8601String(),
        });
        row['answers'] = (row['answers'] as int) + 1;
        final key = e['correct'] == true ? 'correct' : 'incorrect';
        row[key] = (row[key] as int) + 1;
      }
    }
    for (final row in rows) {
      final total = row['answers'] as int;
      if (total > 0) row['accuracy'] = 100 * (row['correct'] as int) / total;
    }
    return rows;
  }
}
