import 'study_plan.dart';

/// Review-task progress is based on saved task states, not measured learning.
class ReviewFollowup {
  static List<Map<String, dynamic>> reviewTasks(
      List<Map<String, dynamic>> plan) {
    final errors = StudyPlan.validate(plan);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return plan
        .where((row) => row['source'] == 'assessment_review')
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
  }

  static Map<String, int> summary(List<Map<String, dynamic>> plan,
      {DateTime? today}) {
    final reviews = reviewTasks(plan);
    final day = today ?? DateTime.now();
    final current = DateTime(day.year, day.month, day.day);
    final done = reviews.where((row) => row['done'] == true).length;
    final overdue = reviews
        .where((row) =>
            row['done'] != true &&
            DateTime.parse(row['date'] as String).isBefore(current))
        .length;
    return {
      'total': reviews.length,
      'completed': done,
      'remaining': reviews.length - done,
      'overdue': overdue,
      'completionPercent': reviews.isEmpty ? 0 : (100 * done ~/ reviews.length),
    };
  }
}
