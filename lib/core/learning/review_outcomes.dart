import 'assessment_trends.dart';
import 'review_followup.dart';

/// Descriptive comparison around a scheduled review date. This is NOT a causal
/// effect estimate: task completion timestamps and question-level scores are
/// not available in the existing data format.
class ReviewOutcomes {
  static List<Map<String, dynamic>> compare({
    required List<Map<String, dynamic>> history,
    required List<Map<String, dynamic>> plan,
  }) {
    final reviews = ReviewFollowup.reviewTasks(plan);
    final results = <Map<String, dynamic>>[];
    for (final task in reviews) {
      if (task['done'] != true) continue;
      // Prefer the recorded completion time; older plans use scheduled dates.
      final completed =
          DateTime.tryParse(task['completedAt']?.toString() ?? '');
      final date =
          completed ?? DateTime.tryParse(task['date']?.toString() ?? '');
      if (date == null) continue;
      final cutoff = DateTime(date.year, date.month, date.day);
      final before = <Map<String, dynamic>>[];
      final after = <Map<String, dynamic>>[];
      for (final point in AssessmentTrends.timeline(history)) {
        final time = point['date'] as DateTime;
        if (time.isBefore(cutoff)) {
          before.add(point);
        } else if (!time.isBefore(cutoff.add(const Duration(days: 1)))) {
          after.add(point);
        }
      }
      if (before.isEmpty || after.isEmpty) continue;
      final previous = before.last['percent'] as int;
      final subsequent = after.first['percent'] as int;
      results.add({
        'taskId': task['id'],
        'title': task['title'],
        'scheduledDate': task['date'],
        'comparisonBasis': completed == null ? 'scheduled' : 'recorded',
        'comparisonDate': date.toIso8601String(),
        'beforePercent': previous,
        'afterPercent': subsequent,
        'changePoints': subsequent - previous,
      });
    }
    return results;
  }
}
