import 'question_governance.dart';

/// Objective multiple-choice assessment, separate from self-reported recall.
/// An answer is never inferred from the order in which choices are displayed.
class ObjectiveQuiz {
  static const questionsKey = 'objective_question_bank_v1';
  static const attemptsKey = 'objective_quiz_attempts_v1';

  static String? validate(Map<String, dynamic> question) {
    if (question['id'] is! String ||
        (question['id'] as String).trim().isEmpty) {
      return 'معرّف السؤال مطلوب';
    }
    if (question['prompt'] is! String ||
        (question['prompt'] as String).trim().isEmpty) {
      return 'نص السؤال مطلوب';
    }
    final options = question['options'];
    if (options is! List ||
        options.length != 4 ||
        options.any((v) => v is! String || v.trim().isEmpty)) {
      return 'أدخل أربع إجابات غير فارغة';
    }
    final normalized =
        options.cast<String>().map((e) => e.trim().toLowerCase());
    if (normalized.toSet().length != 4) return 'لا يمكن تكرار خيارات الإجابة';
    if (question['correctIndex'] is! int ||
        (question['correctIndex'] as int) < 0 ||
        (question['correctIndex'] as int) > 3) {
      return 'اختر رقم الإجابة الصحيحة';
    }
    final skillId = question['skillId'];
    if (skillId != null &&
        (skillId is! String ||
            skillId.length > 120 ||
            (skillId.isNotEmpty && skillId.trim() != skillId))) {
      return 'معرّف المهارة المرتبطة غير صالح';
    }
    // Optional difficulty level: 1 easy, 2 medium, 3 hard (QuizPractice).
    final difficulty = question['difficulty'];
    if (difficulty != null &&
        (difficulty is! int || difficulty < 1 || difficulty > 3)) {
      return 'مستوى الصعوبة غير صالح';
    }
    return QuestionGovernance.metadataIssue(question);
  }

  /// Marker for a question left unanswered when a timed attempt ends.
  static const unanswered = -1;

  static Map<String, dynamic> grade({
    required List<Map<String, dynamic>> questions,
    required List<int> answers,
    required DateTime completedAt,
    String trackId = '',
    bool allowUnanswered = false,
  }) {
    if (questions.isEmpty || questions.length != answers.length) {
      throw ArgumentError('الأسئلة والإجابات يجب أن تتطابق');
    }
    final bySubject = <String, Map<String, int>>{};
    final missed = <Map<String, dynamic>>[];
    var correct = 0;
    final questionEvidence = <Map<String, dynamic>>[];
    for (var i = 0; i < questions.length; i++) {
      final question = questions[i];
      final issue = validate(question);
      if (issue != null) throw FormatException(issue);
      final skipped = allowUnanswered && answers[i] == unanswered;
      if (!skipped && (answers[i] < 0 || answers[i] > 3)) {
        throw RangeError.range(answers[i], 0, 3, 'answers[$i]');
      }
      // Level at the moment of grading: a later change of the question's
      // level must not move this attempt to another level in reports.
      final level = QuestionLevels.of(question);
      final subject = (question['subject']?.toString().trim() ?? '').isEmpty
          ? 'غير مصنف'
          : question['subject'].toString().trim();
      final counts =
          bySubject.putIfAbsent(subject, () => {'total': 0, 'correct': 0});
      counts['total'] = counts['total']! + 1;
      final hit = answers[i] == question['correctIndex'];
      questionEvidence.add({
        'questionId': question['id'],
        'skillId': question['skillId']?.toString() ?? '',
        'skillVersion': question['skillVersion']?.toString() ?? '',
        'questionVersion': question['updatedAt']?.toString() ?? '',
        'difficulty': level,
        'correct': hit,
        if (skipped) 'unanswered': true,
      });
      if (hit) {
        correct++;
        counts['correct'] = counts['correct']! + 1;
      } else {
        missed.add({
          'questionId': question['id'],
          'question': question['prompt'],
          'subject': subject,
          'selectedIndex': answers[i],
          if (skipped) 'unanswered': true,
          'difficulty': level,
          'correctIndex': question['correctIndex'],
          'correctAnswer':
              (question['options'] as List)[question['correctIndex'] as int],
          'explanation': question['explanation']?.toString() ?? '',
        });
      }
    }
    return {
      'id': 'objective_${completedAt.microsecondsSinceEpoch}',
      'completedAt': completedAt.toIso8601String(),
      'grading': 'objective_auto',
      'total': questions.length,
      'correct': correct,
      'percent': (correct * 100 / questions.length).round(),
      'bySubject': bySubject,
      'missed': missed,
      'questionEvidence': questionEvidence,
      'trackId': trackId,
    };
  }
}
