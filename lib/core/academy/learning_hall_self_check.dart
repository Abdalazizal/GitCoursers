/// Learner's optional, UNVERIFIED self-evaluation of a lesson's outcome.
/// Never use as an institutional grade, unlock, competency, attendance or exam.
class LearningHallSelfCheck {
  const LearningHallSelfCheck._();
  static const key = 'academy_learning_hall_selfcheck_v663';
  static const states = <String>{'needs_review', 'practicing', 'confident'};
  static const maxRows = 300;

  static List<String> validate(List<Map<String, dynamic>> rows) {
    final errors = <String>[], ids = <String>{};
    if (rows.length > maxRows) {
      errors.add('تجاوز عدد سجلات التقييم الذاتي الحد');
    }
    for (final row in rows) {
      final id = row['id'],
          source = row['sourceVersion'],
          updated = row['updatedAt'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          !ids.add(id) ||
          source is! String ||
          DateTime.tryParse(source) == null ||
          updated is! String ||
          DateTime.tryParse(updated) == null ||
          !states.contains(row['confidence']) ||
          row['attempts'] is! int ||
          row['attempts'] < 1 ||
          row['attempts'] > 10000 ||
          row.keys.any((k) => !{
                'id',
                'sourceVersion',
                'updatedAt',
                'confidence',
                'attempts'
              }.contains(k))) {
        errors.add('تقييم ذاتي غير صالح أو متكرر');
      }
    }
    return errors;
  }

  static List<Map<String, dynamic>> setRating({
    required List<Map<String, dynamic>> current,
    required String lessonId,
    required String sourceVersion,
    required String confidence,
    DateTime? now,
  }) {
    final problems = validate(current);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    if (lessonId.isEmpty ||
        lessonId.length > 120 ||
        DateTime.tryParse(sourceVersion) == null ||
        !states.contains(confidence)) {
      throw const FormatException('تقييم أو مرجع درس غير صالح');
    }
    final found = current.where((r) => r['id'] == lessonId).firstOrNull;
    if (found == null && current.length >= maxRows) {
      throw const FormatException('عدد التقييمات كبير');
    }
    final next = [
      for (final row in current)
        if (row['id'] != lessonId) Map<String, dynamic>.from(row),
      {
        'id': lessonId,
        'sourceVersion': sourceVersion,
        'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
        'confidence': confidence,
        'attempts': (found?['attempts'] as int? ?? 0) + 1
      },
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }
}
