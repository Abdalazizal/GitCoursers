import 'day_plan_schedule.dart';
import 'study_plan.dart';
import 'study_planner.dart';
import 'study_duration.dart';

/// Creates one-off calendar sessions from a saved study plan.
/// Existing sessions and already imported plan items are preserved.
class PlanCalendarBridge {
  static List<Map<String, dynamic>> merge(
    List<Map<String, dynamic>> sessions,
    List<Map<String, dynamic>> plan, {
    int hour = 17,
    int minute = 0,
  }) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw const FormatException('وقت الدراسة غير صالح');
    }
    final result = sessions.map((e) => Map<String, dynamic>.from(e)).toList();
    final imported = <String>{
      for (final row in result)
        if (row['sourcePlanId'] is String) row['sourcePlanId'] as String,
    };
    for (final task in plan) {
      if (task['done'] == true) continue;
      final id = task['id']?.toString() ?? '';
      final date = StudyPlan.parseDateOnly(task['date']);
      final exactSeconds = StudyDuration.seconds(task);
      if (id.isEmpty ||
          date == null ||
          exactSeconds < 1 ||
          exactSeconds > 28800) {
        throw const FormatException('مهمة دراسية غير صالحة');
      }
      if (!imported.add(id)) continue;
      final start = DayPlanSchedule.start(task) ??
          DateTime(date.year, date.month, date.day, hour, minute);
      final row = <String, dynamic>{
        'id': 'plan:$id',
        'sourcePlanId': id,
        'sourceNodeId': task['nodeId'],
        'title': task['title']?.toString() ?? 'مهمة دراسية',
        'subject': 'خطة المسار التعليمي',
        'startsAt': start.toIso8601String(),
        'durationMinutes': StudyDuration.roundedMinutes(exactSeconds),
        'durationSeconds': exactSeconds,
        'priority': 'normal',
        'category': 'study',
        'repeat': 'none',
        'done': false,
      };
      if (!StudyPlanner.validSession(row)) {
        throw const FormatException('جلسة غير صالحة');
      }
      result.add(row);
    }
    return result;
  }

  static int completedCount(List<Map<String, dynamic>> plan) =>
      plan.where((row) => row['done'] == true).length;
}
