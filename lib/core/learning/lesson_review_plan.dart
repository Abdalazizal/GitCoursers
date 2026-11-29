import 'study_plan.dart';
import 'study_duration.dart';

/// Adds review tasks from explicitly linked missed questions without replacing
/// an existing study plan. Review suggestions are not mastery measurements.
class LessonReviewPlan {
  static List<Map<String, dynamic>> merge({
    required List<Map<String, dynamic>> existing,
    required List<Map<String, dynamic>> recommendations,
    required DateTime start,
    int days = 7,
    int dailyMinutes = 60,
    int minutesPerTask = 30,
    int? dailySeconds,
    int? secondsPerTask,
  }) {
    final budget = dailySeconds ?? dailyMinutes * 60;
    final perTask = secondsPerTask ?? minutesPerTask * 60;
    if (days < 1 ||
        days > 90 ||
        budget < 1 ||
        budget > 28800 ||
        perTask < 1 ||
        perTask > budget) {
      throw const FormatException('إعدادات خطة المراجعة غير صالحة');
    }
    if (StudyPlan.validate(existing).isNotEmpty) {
      throw const FormatException('الخطة الحالية تحتوي على بيانات غير صالحة');
    }
    final result =
        existing.map((row) => Map<String, dynamic>.from(row)).toList();
    final existingNodes = <String>{
      for (final row in existing)
        if (row['nodeId'] is String) row['nodeId'] as String,
    };
    final existingIds = <String>{
      for (final row in existing) row['id'] as String
    };
    final capacity = budget ~/ perTask;
    var added = 0;
    for (final item in recommendations) {
      if (added >= days * capacity) break;
      final nodeId = item['nodeId'];
      final title = item['title'];
      final missed = item['missedCount'];
      if (nodeId is! String ||
          nodeId.isEmpty ||
          title is! String ||
          title.trim().isEmpty ||
          missed is! int ||
          missed <= 0 ||
          existingNodes.contains(nodeId)) {
        continue;
      }
      final date =
          DateTime(start.year, start.month, start.day + (added ~/ capacity));
      final day = date.toIso8601String().substring(0, 10);
      final id = 'review:$day:$nodeId';
      if (!existingIds.add(id)) continue;
      existingNodes.add(nodeId);
      result.add({
        'id': id,
        'nodeId': nodeId,
        'title': 'مراجعة: $title',
        'level': 'review',
        'date': day,
        'minutes': StudyDuration.roundedMinutes(perTask),
        'durationSeconds': perTask,
        'done': false,
        'source': 'assessment_review',
        'missedCountAtCreation': missed,
      });
      added++;
    }
    return result;
  }
}
