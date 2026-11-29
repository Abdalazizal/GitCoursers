import 'study_plan.dart';
import 'study_duration.dart';

/// Local, deterministic study-plan metrics. A completed task is credited on its
/// scheduled day because the current schema does not record actual completion time.
class PlanAdherence {
  static Map<String, int> calculate(List<Map<String, dynamic>> plan,
      {DateTime? today}) {
    final issues = StudyPlan.validate(plan);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    final now = today ?? DateTime.now();
    final day = DateTime(now.year, now.month, now.day);
    var due = 0, dueDone = 0, overdue = 0, upcoming = 0;
    var plannedMinutes = 0, completedMinutes = 0, remainingMinutes = 0;
    var plannedSeconds = 0, completedSeconds = 0, remainingSeconds = 0;
    for (final task in plan) {
      final scheduled = DateTime.parse(task['date'] as String);
      final done = task['done'] == true;
      final seconds = StudyDuration.seconds(task);
      final minutes = StudyDuration.roundedMinutes(seconds);
      plannedMinutes += minutes;
      plannedSeconds += seconds;
      if (done) {
        completedMinutes += minutes;
        completedSeconds += seconds;
      } else {
        remainingMinutes += minutes;
        remainingSeconds += seconds;
      }
      if (!scheduled.isAfter(day)) {
        due++;
        if (done) {
          dueDone++;
        }
        if (!done && scheduled.isBefore(day)) overdue++;
      } else if (!done) {
        upcoming++;
      }
    }
    return {
      'total': plan.length,
      'completed': plan.where((task) => task['done'] == true).length,
      'due': due,
      'dueCompleted': dueDone,
      'overdue': overdue,
      'upcoming': upcoming,
      'plannedMinutes': plannedMinutes,
      'completedMinutes': completedMinutes,
      'remainingMinutes': remainingMinutes,
      'plannedSeconds': plannedSeconds,
      'completedSeconds': completedSeconds,
      'remainingSeconds': remainingSeconds,
      'adherencePercent': due == 0 ? 0 : (100 * dueDone ~/ due),
      'completionPercent': plan.isEmpty
          ? 0
          : (100 * plan.where((t) => t['done'] == true).length ~/ plan.length),
    };
  }
}
