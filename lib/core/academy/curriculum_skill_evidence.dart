import '../assessments/objective_quiz.dart';
import 'academy_curriculum.dart';

/// Evidence of a *local* objective practice assessment. This is not an
/// institution credential, server authorization, or tamper-proof certificate.
///
/// A tagged skill needs >=3 distinct, currently active questions answered in
/// one saved attempt, with at least 80% correct. Snapshots must agree with the
/// current question and published skill versions. Unlinked/legacy attempts do
/// not manufacture competence evidence. A revision invalidates older practice
/// evidence without deleting the historical attempt.
class CurriculumSkillEvidence {
  const CurriculumSkillEvidence._();
  static const minimumQuestions = 3;
  static const passPercent = 80;

  static Set<String> passedSkillIds({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> questions,
    required List<Map<String, dynamic>> attempts,
  }) {
    final skillById = <String, Map<String, dynamic>>{
      for (final node in nodes)
        if (node['type'] == 'skill') node['id'].toString(): node,
    };
    final questionById = <String, Map<String, dynamic>>{
      for (final question in questions)
        if (ObjectiveQuiz.validate(question) == null &&
            question['archived'] != true)
          question['id'].toString(): question,
    };
    final passed = <String>{};
    for (final attempt in attempts) {
      if (attempt['grading'] != 'objective_auto') continue;
      final raw = attempt['questionEvidence'];
      if (raw is! List || raw.length != attempt['total'] || raw.length > 2000) {
        continue;
      }
      final total = attempt['total'];
      final correct = attempt['correct'];
      if (total is! int ||
          total <= 0 ||
          correct is! int ||
          correct < 0 ||
          correct > total) {
        continue;
      }
      final grouped = <String, List<bool>>{};
      final ids = <String>{};
      var countedCorrect = 0;
      var valid = true;
      for (final rawRow in raw) {
        if (rawRow is! Map ||
            rawRow['questionId'] is! String ||
            rawRow['correct'] is! bool ||
            !ids.add(rawRow['questionId'] as String)) {
          valid = false;
          break;
        }
        if (rawRow['correct'] == true) countedCorrect++;
        final skillId = rawRow['skillId'];
        if (skillId is! String) {
          valid = false;
          break;
        }
        if (skillId.isEmpty) continue;
        final skill = skillById[skillId];
        final question = questionById[rawRow['questionId']];
        if (skill == null ||
            question == null ||
            !AcademyCurriculum.isVisible(skillId, nodes) ||
            skill['updatedAt'] != rawRow['skillVersion'] ||
            question['skillId'] != skillId ||
            question['updatedAt'] != rawRow['questionVersion']) {
          continue;
        }
        grouped
            .putIfAbsent(skillId, () => <bool>[])
            .add(rawRow['correct'] as bool);
      }
      if (!valid ||
          countedCorrect != correct ||
          attempt['percent'] != (100 * correct / total).round()) {
        continue;
      }
      for (final entry in grouped.entries) {
        final skillQuestions = entry.value;
        if (skillQuestions.length >= minimumQuestions &&
            skillQuestions.where((v) => v).length * 100 >=
                skillQuestions.length * passPercent) {
          passed.add(entry.key);
        }
      }
    }
    return passed;
  }
}
