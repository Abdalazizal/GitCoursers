import 'study_plan.dart';
import 'study_duration.dart';

/// Weekly scheduled-work summary. Completion is attributed to the planned date,
/// not the actual completion timestamp (which is not stored in V3.39 records).
class WeeklyPlanReport {
  static DateTime weekStart(DateTime date) {
    final day = DateTime(date.year, date.month, date.day);
    return day.subtract(Duration(days: day.weekday - DateTime.monday));
  }

  static Map<String, dynamic> calculate(List<Map<String, dynamic>> plan,
      {DateTime? today, DateTime? weekOf}) {
    final errors = StudyPlan.validate(plan);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final now = today ?? DateTime.now();
    final start = weekStart(weekOf ?? now);
    final end = start.add(const Duration(days: 7));
    final currentDay = DateTime(now.year, now.month, now.day);
    final days = <Map<String, int>>[];
    var total = 0, completed = 0, due = 0, dueCompleted = 0;
    var overdue = 0;
    var plannedSeconds = 0, completedSeconds = 0;
    for (var i = 0; i < 7; i++) {
      final date = start.add(Duration(days: i));
      final entries = plan.where((row) {
        final scheduled = DateTime.parse(row['date'] as String);
        return !scheduled.isBefore(date) &&
            scheduled.isBefore(date.add(const Duration(days: 1)));
      }).toList();
      final dayCompleted = entries.where((row) => row['done'] == true).length;
      final daySeconds =
          entries.fold<int>(0, (sum, row) => sum + StudyDuration.seconds(row));
      final dayDoneSeconds = entries
          .where((row) => row['done'] == true)
          .fold<int>(0, (sum, row) => sum + StudyDuration.seconds(row));
      final dayMinutes = StudyDuration.roundedMinutes(daySeconds);
      final dayDoneMinutes = StudyDuration.roundedMinutes(dayDoneSeconds);
      plannedSeconds += daySeconds;
      completedSeconds += dayDoneSeconds;
      final isDue = !date.isAfter(currentDay);
      total += entries.length;
      completed += dayCompleted;
      if (isDue) {
        due += entries.length;
        dueCompleted += dayCompleted;
      }
      if (date.isBefore(currentDay)) overdue += entries.length - dayCompleted;
      days.add({
        'weekday': i + 1,
        'total': entries.length,
        'completed': dayCompleted,
        'minutes': dayMinutes,
        'completedMinutes': dayDoneMinutes,
        'durationSeconds': daySeconds,
        'completedSeconds': dayDoneSeconds
      });
    }
    return {
      'start': start.toIso8601String().substring(0, 10),
      'endExclusive': end.toIso8601String().substring(0, 10),
      'total': total,
      'completed': completed,
      'due': due,
      'dueCompleted': dueCompleted,
      'overdue': overdue,
      'plannedMinutes': StudyDuration.roundedMinutes(plannedSeconds),
      'completedMinutes': StudyDuration.roundedMinutes(completedSeconds),
      'plannedSeconds': plannedSeconds,
      'completedSeconds': completedSeconds,
      'completionPercent': total == 0 ? 0 : 100 * completed ~/ total,
      'adherencePercent': due == 0 ? 0 : 100 * dueCompleted ~/ due,
      'days': days,
    };
  }
}
