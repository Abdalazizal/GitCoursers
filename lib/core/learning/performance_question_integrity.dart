import '../export/safe_csv.dart';

/// Read-only verification of question-to-skill links against the current bank.
/// Historic evidence is not silently rewritten when a question changes.
class PerformanceQuestionIntegrity {
  static Map<String, dynamic> inspect({
    required List<Map<String, dynamic>> questions,
    required List<Map<String, dynamic>> attempts,
    required List<Map<String, dynamic>> nodes,
    required DateTime start,
    required DateTime end,
    String track = 'all',
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid window');
    final bank = <String, Map<String, dynamic>>{};
    final duplicateQuestions = <String>{};
    for (final q in questions) {
      final id = q['id']?.toString().trim() ?? '';
      if (id.isEmpty) continue;
      if (bank.containsKey(id)) duplicateQuestions.add(id);
      bank[id] = q;
    }
    final skills = <String, int>{};
    for (final n in nodes) {
      if (n['level'] != 8) continue;
      final id = n['id']?.toString().trim() ?? '';
      if (id.isNotEmpty) skills[id] = (skills[id] ?? 0) + 1;
    }
    final rows = <Map<String, dynamic>>[];
    final seen = <String>{};
    var valid = 0, missingQuestion = 0, duplicateQuestion = 0;
    var skillMismatch = 0, missingSkill = 0, ambiguousSkill = 0;
    var changedQuestion = 0, malformed = 0, duplicateAttempts = 0;
    for (final attempt in attempts) {
      if (attempt['grading'] != 'objective_auto') continue;
      final at = DateTime.tryParse(attempt['completedAt']?.toString() ?? '')
          ?.toLocal();
      if (at == null || at.isBefore(start) || at.isAfter(end)) continue;
      if (track != 'all' && attempt['trackId']?.toString() != track) continue;
      final attemptId = attempt['id']?.toString() ?? '';
      if (attemptId.isNotEmpty && !seen.add(attemptId)) {
        duplicateAttempts++;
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
        final questionId = item['questionId']?.toString().trim() ?? '';
        final skillId = item['skillId']?.toString().trim() ?? '';
        final q = bank[questionId];
        String status;
        if (questionId.isEmpty) {
          malformed++;
          status = 'invalid_evidence';
        } else if (duplicateQuestions.contains(questionId)) {
          duplicateQuestion++;
          status = 'duplicate_question';
        } else if (q == null) {
          missingQuestion++;
          status = 'missing_question';
        } else if (skillId.isEmpty || skills[skillId] == null) {
          missingSkill++;
          status = 'missing_skill';
        } else if (skills[skillId]! > 1) {
          ambiguousSkill++;
          status = 'ambiguous_skill';
        } else if (q['skillId']?.toString().trim() != skillId) {
          skillMismatch++;
          status = 'skill_mismatch';
        } else if ((item['questionVersion']?.toString() ?? '').isNotEmpty &&
            (q['updatedAt']?.toString() ?? '') !=
                item['questionVersion']?.toString()) {
          changedQuestion++;
          status = 'question_version_changed';
        } else {
          valid++;
          status = 'linked';
        }
        rows.add({
          'attemptId': attemptId,
          'questionId': questionId,
          'skillId': skillId,
          'status': status
        });
      }
    }
    return {
      'checked': rows.length,
      'linked': valid,
      'missingQuestion': missingQuestion,
      'duplicateQuestion': duplicateQuestion,
      'missingSkill': missingSkill,
      'ambiguousSkill': ambiguousSkill,
      'skillMismatch': skillMismatch,
      'questionVersionChanged': changedQuestion,
      'invalidEvidence': malformed,
      'duplicateAttempts': duplicateAttempts,
      'rows': rows
    };
  }

  static String csv(Map<String, dynamic> report, DateTime start, DateTime end) {
    String cell(Object? input) => SafeCsv.cell(input);
    final rows = <List<Object?>>[
      ['section', 'id', 'field', 'value'],
      ['window', 'start', 'iso8601', start.toIso8601String()],
      ['window', 'end', 'iso8601', end.toIso8601String()],
      for (final key in [
        'checked',
        'linked',
        'missingQuestion',
        'duplicateQuestion',
        'missingSkill',
        'ambiguousSkill',
        'skillMismatch',
        'questionVersionChanged',
        'invalidEvidence',
        'duplicateAttempts'
      ])
        ['summary', 'all', key, report[key]],
      for (final row in (report['rows'] as List))
        ['question', row['questionId'], row['attemptId'], row['status']],
    ];
    return '\uFEFF${rows.map((r) => r.map(cell).join(',')).join('\r\n')}\r\n';
  }
}
