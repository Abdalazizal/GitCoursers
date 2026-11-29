/// Offline self-assessment. A learner grades their recall after revealing the answer;
/// these scores are not automatically verified.
class AssessmentEngine {
  static const historyKey = 'stage3_assessment_history';

  static Map<String, dynamic> result({
    required List<Map<String, dynamic>> questions,
    required List<bool> recalled,
    required DateTime completedAt,
    String trackId = '',
  }) {
    if (questions.isEmpty || questions.length != recalled.length) {
      throw ArgumentError(
          'Questions and responses must be nonempty and aligned');
    }
    final bySubject = <String, Map<String, int>>{};
    for (var i = 0; i < questions.length; i++) {
      final subject = (questions[i]['field2']?.toString().trim() ?? '').isEmpty
          ? 'غير مصنف'
          : questions[i]['field2'].toString().trim();
      final stat =
          bySubject.putIfAbsent(subject, () => {'total': 0, 'correct': 0});
      stat['total'] = stat['total']! + 1;
      if (recalled[i]) stat['correct'] = stat['correct']! + 1;
    }
    final correct = recalled.where((value) => value).length;
    return {
      'id': completedAt.microsecondsSinceEpoch.toString(),
      'completedAt': completedAt.toIso8601String(),
      'total': questions.length,
      'correct': correct,
      'percent': (100 * correct / questions.length).round(),
      'bySubject': bySubject,
      'missed': [
        for (var i = 0; i < questions.length; i++)
          if (!recalled[i])
            {
              'question': questions[i]['field0']?.toString() ?? '',
              'questionId': questions[i]['id']?.toString() ?? '',
              'answer': questions[i]['field1']?.toString() ?? '',
              'subject': questions[i]['field2']?.toString() ?? '',
              'sourceId': questions[i]['sourceId']?.toString() ?? '',
              'startMs': questions[i]['startMs'],
            }
      ],
      'grading': 'self_reported',
      'trackId': trackId,
    };
  }

  static List<String> reviewSubjects(Map<String, dynamic> result) {
    final raw = Map<String, dynamic>.from(result['bySubject'] as Map);
    final entries = raw.entries.toList()
      ..sort((a, b) {
        final aa = Map<String, dynamic>.from(a.value as Map);
        final bb = Map<String, dynamic>.from(b.value as Map);
        final aRate = (aa['correct'] as num) / (aa['total'] as num);
        final bRate = (bb['correct'] as num) / (bb['total'] as num);
        return aRate.compareTo(bRate);
      });
    return entries
        .where((entry) {
          final v = Map<String, dynamic>.from(entry.value as Map);
          return (v['correct'] as num) < (v['total'] as num);
        })
        .map((entry) => entry.key)
        .toList();
  }
}
