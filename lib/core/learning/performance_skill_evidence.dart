import '../export/safe_csv.dart';

/// Read-only question-level evidence from objectively graded quiz attempts.
/// No skill is inferred when the attempt does not explicitly record a skillId.
class PerformanceSkillEvidence {
  static DateTime? _date(Object? v) =>
      DateTime.tryParse(v?.toString() ?? '')?.toLocal();
  static bool _inWindow(Object? v, DateTime a, DateTime b) {
    final t = _date(v);
    return t != null && !t.isBefore(a) && !t.isAfter(b);
  }

  static Map<String, dynamic> analyze({
    required List<Map<String, dynamic>> attempts,
    required DateTime start,
    required DateTime end,
    String track = 'all',
    String subject = 'all',
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid time window');
    final skills = <String, Map<String, dynamic>>{};
    final questions = <String, Map<String, dynamic>>{};
    var attemptsIncluded = 0, questionsIncluded = 0, missingSkill = 0;
    var invalidEvidence = 0, wrongAnswers = 0;
    final seenAttempts = <String>{};
    for (final attempt in attempts) {
      if (attempt['grading'] != 'objective_auto' ||
          !_inWindow(attempt['completedAt'], start, end)) {
        continue;
      }
      if (track != 'all' && attempt['trackId']?.toString() != track) continue;
      // The attempt evidence does not store a trustworthy subject per question.
      // Do not attribute a question to the selected subject by guessing.
      if (subject != 'all') continue;
      final id = attempt['id']?.toString() ?? '';
      if (id.isNotEmpty && !seenAttempts.add(id)) {
        invalidEvidence++;
        continue;
      }
      final evidence = attempt['questionEvidence'];
      if (evidence is! List) {
        invalidEvidence++;
        continue;
      }
      attemptsIncluded++;
      final at = _date(attempt['completedAt'])!;
      for (final item in evidence) {
        if (item is! Map) {
          invalidEvidence++;
          continue;
        }
        final questionId = item['questionId']?.toString().trim() ?? '';
        final skillId = item['skillId']?.toString().trim() ?? '';
        final correct = item['correct'];
        if (questionId.isEmpty || correct is! bool) {
          invalidEvidence++;
          continue;
        }
        questionsIncluded++;
        if (!correct) wrongAnswers++;
        if (skillId.isEmpty) {
          missingSkill++;
          continue;
        }
        final key = '$skillId\u0000$questionId';
        final q = questions.putIfAbsent(
            key,
            () => <String, dynamic>{
                  'skillId': skillId,
                  'questionId': questionId,
                  'attempts': 0,
                  'incorrect': 0,
                  'latestAt': at,
                });
        q['attempts'] = (q['attempts'] as int) + 1;
        if (!correct) q['incorrect'] = (q['incorrect'] as int) + 1;
        if (at.isAfter(q['latestAt'] as DateTime)) q['latestAt'] = at;
        final s = skills.putIfAbsent(
            skillId,
            () => <String, dynamic>{
                  'skillId': skillId,
                  'answers': 0,
                  'correct': 0,
                  'incorrect': 0,
                  'firstHalfCorrect': 0,
                  'firstHalfTotal': 0,
                  'secondHalfCorrect': 0,
                  'secondHalfTotal': 0,
                  'events': <Map<String, dynamic>>[],
                });
        (s['events'] as List<Map<String, dynamic>>)
            .add({'at': at, 'correct': correct});
        s['answers'] = (s['answers'] as int) + 1;
        if (correct) {
          s['correct'] = (s['correct'] as int) + 1;
        } else {
          s['incorrect'] = (s['incorrect'] as int) + 1;
        }
      }
    }
    final skillRows = skills.values.map((s) {
      final events = (s['events'] as List<Map<String, dynamic>>)
        ..sort((a, b) => (a['at'] as DateTime).compareTo(b['at'] as DateTime));
      final half = events.length ~/ 2;
      final first = events.take(half).where((e) => e['correct'] == true).length;
      final second =
          events.skip(half).where((e) => e['correct'] == true).length;
      return <String, dynamic>{
        'skillId': s['skillId'],
        'answers': s['answers'],
        'correct': s['correct'],
        'incorrect': s['incorrect'],
        'accuracy': 100 * (s['correct'] as int) / (s['answers'] as int),
        'changePoints': half >= 2
            ? 100 * second / (events.length - half) - 100 * first / half
            : null,
        'enoughEvidence': (s['answers'] as int) >= 4,
      };
    }).toList()
      ..sort(
          (a, b) => (b['incorrect'] as int).compareTo(a['incorrect'] as int));
    final repeated = questions.values
        .where((q) => (q['incorrect'] as int) >= 2)
        .toList()
      ..sort(
          (a, b) => (b['incorrect'] as int).compareTo(a['incorrect'] as int));
    return {
      'attempts': attemptsIncluded,
      'questions': questionsIncluded,
      'wrongAnswers': wrongAnswers,
      'missingSkill': missingSkill,
      'invalidEvidence': invalidEvidence,
      'skills': skillRows,
      'repeatedErrors': repeated,
      'subjectLimited': subject != 'all',
    };
  }

  static String csv(Map<String, dynamic> result, DateTime start, DateTime end) {
    String cell(Object? v) => SafeCsv.cell(v);
    final rows = <List<Object?>>[
      ['section', 'id', 'metric', 'value'],
      ['window', 'start', 'value', start.toIso8601String()],
      ['window', 'end', 'value', end.toIso8601String()],
      for (final key in [
        'attempts',
        'questions',
        'wrongAnswers',
        'missingSkill',
        'invalidEvidence'
      ])
        ['summary', 'evidence', key, result[key]],
      for (final s in result['skills'] as List)
        for (final key in [
          'answers',
          'correct',
          'incorrect',
          'accuracy',
          'changePoints',
          'enoughEvidence'
        ])
          ['skill', s['skillId'], key, s[key]],
      for (final q in result['repeatedErrors'] as List)
        ['repeated_error', q['skillId'], '${q['questionId']}', q['incorrect']],
    ];
    return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
