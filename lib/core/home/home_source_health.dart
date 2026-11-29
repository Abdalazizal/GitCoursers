import '../learning/assessment_engine.dart';
import '../learning/learning_graph.dart';
import '../learning/lesson_progress.dart';
import '../learning/study_plan.dart';

/// Checks the integrity of the sources used for home summaries. A malformed
/// collection must never be represented as an authoritative zero or score.
class HomeSourceHealth {
  static Map<String, String> problems({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
  }) {
    final result = <String, String>{};
    if (StudyPlan.validate(tasks).isNotEmpty) {
      result[StudyPlan.key] = 'الخطة الدراسية غير صالحة';
    }
    if (LearningGraph.validate(nodes).isNotEmpty) {
      result[LearningGraph.key] = 'خريطة التعلم غير صالحة';
    }
    if (LessonProgress.validate(progress).isNotEmpty) {
      result[LessonProgress.key] = 'سجل تقدم الدروس غير صالح';
    }
    if (!assessmentsValid(assessments)) {
      result[AssessmentEngine.historyKey] = 'سجل محاولات التقييم غير صالح';
    }
    return result;
  }

  static bool assessmentsValid(List<Map<String, dynamic>> assessments) {
    final ids = <String>{};
    for (final row in assessments) {
      final id = row['id'];
      final stamp = row['completedAt'];
      final percent = row['percent'];
      if (id is! String ||
          id.trim().isEmpty ||
          !ids.add(id) ||
          DateTime.tryParse(stamp?.toString() ?? '') == null ||
          percent is! num ||
          !percent.isFinite ||
          percent < 0 ||
          percent > 100 ||
          row['bySubject'] is! Map) {
        return false;
      }
      final breakdown = row['bySubject'] as Map;
      var totalQuestions = 0;
      var totalRecalled = 0;
      for (final entry in breakdown.entries) {
        if (entry.key is! String ||
            (entry.key as String).trim().isEmpty ||
            entry.value is! Map) {
          return false;
        }
        final counts = entry.value as Map;
        final total = counts['total'];
        final correct = counts['correct'];
        if (total is! int ||
            total <= 0 ||
            correct is! int ||
            correct < 0 ||
            correct > total) {
          return false;
        }
        totalQuestions += total;
        totalRecalled += correct;
      }
      // Old records may contain only a percentage and empty breakdown; retain
      // their compatibility, but never trust contradictory detailed totals.
      if (row.containsKey('total') || row.containsKey('correct')) {
        final total = row['total'];
        final correct = row['correct'];
        if (total is! int ||
            total < 0 ||
            correct is! int ||
            correct < 0 ||
            correct > total) {
          return false;
        }
        if (breakdown.isNotEmpty &&
            (totalQuestions != total || totalRecalled != correct)) {
          return false;
        }
        if (total > 0 && (100 * correct / total).round() != percent) {
          return false;
        }
      }
    }
    return true;
  }
}
