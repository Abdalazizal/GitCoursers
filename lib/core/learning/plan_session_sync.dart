import 'day_plan_schedule.dart';
import 'task_completion.dart';
import 'study_plan.dart';
import 'study_duration.dart';
import '../home/home_hub.dart';

/// Reconciles completion of one-off calendar sessions imported from a plan.
/// Only explicitly linked sessions affect the study plan. Unrelated sessions
/// and tasks are never modified.
class PlanSessionSync {
  static List<Map<String, dynamic>> reconcile(
      List<Map<String, dynamic>> plan, List<Map<String, dynamic>> sessions,
      {DateTime? syncedAt}) {
    final errors = StudyPlan.validate(plan);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final completion = <String, bool>{};
    for (final session in sessions) {
      final id = session['sourcePlanId'];
      if (id is! String || id.isEmpty) continue;
      // Deleted or cancelled appointments do not erase existing progress.
      if (session['done'] == true) completion[id] = true;
    }
    return plan
        .map((task) => completion[task['id']] == true && task['done'] != true
            ? TaskCompletion.update(task, true, at: syncedAt)
            : task)
        .toList();
  }

  /// Reflect only explicit plan-task changes into imported one-off calendar
  /// sessions. Never change unrelated or custom-rescheduled appointments.
  /// Reopening a plan task does not erase a completed calendar event.
  static List<Map<String, dynamic>> reflectPlanChanges(
      List<Map<String, dynamic>> previous,
      List<Map<String, dynamic>> updated,
      List<Map<String, dynamic>> sessions) {
    if (StudyPlan.validate(previous).isNotEmpty ||
        StudyPlan.validate(updated).isNotEmpty) {
      throw const FormatException('Invalid study plan');
    }
    final before = {for (final row in previous) row['id']?.toString(): row};
    final after = {for (final row in updated) row['id']?.toString(): row};
    return sessions.map((s) {
      final id = s['sourcePlanId'];
      if (id is! String || !before.containsKey(id) || !after.containsKey(id)) {
        return s;
      }
      final oldTask = before[id]!;
      final newTask = after[id]!;
      final copy = Map<String, dynamic>.from(s);
      if (s['done'] != true &&
          StudyDuration.seconds(oldTask) != StudyDuration.seconds(newTask) &&
          StudyDuration.seconds(s, minutesKey: 'durationMinutes') ==
              StudyDuration.seconds(oldTask)) {
        copy['durationSeconds'] = StudyDuration.seconds(newTask);
        copy['durationMinutes'] =
            StudyDuration.roundedMinutes(StudyDuration.seconds(newTask));
      }
      if (oldTask['done'] != true && newTask['done'] == true) {
        copy['done'] = true;
      }
      final originalSession =
          DateTime.tryParse(s['startsAt']?.toString() ?? '');
      final oldDate = HomeHub.validDate(oldTask['date']);
      final newDate = HomeHub.validDate(newTask['date']);
      // Respect calendar edits: only move an appointment if it was still at
      // the date from which the plan task is being moved.
      if (originalSession != null &&
          oldDate != null &&
          newDate != null &&
          oldTask['date'] != newTask['date'] &&
          HomeHub.day(originalSession.toLocal()) == HomeHub.day(oldDate) &&
          s['done'] != true) {
        final wallClock = originalSession.toLocal();
        copy['startsAt'] = DateTime(
                newDate.year,
                newDate.month,
                newDate.day,
                wallClock.hour,
                wallClock.minute,
                wallClock.second,
                wallClock.millisecond,
                wallClock.microsecond)
            .toIso8601String();
      }
      // Propagate an explicitly changed clock appointment only when the
      // imported session still matches the previous task appointment.
      // Independently edited calendar sessions are never overwritten.
      final oldStart = DayPlanSchedule.start(oldTask);
      final newStart = DayPlanSchedule.start(newTask);
      if (s['done'] != true &&
          oldStart != null &&
          newStart != null &&
          oldStart != newStart &&
          originalSession != null &&
          originalSession.isAtSameMomentAs(oldStart)) {
        copy['startsAt'] = newStart.toIso8601String();
      }
      return copy;
    }).toList();
  }

  static Map<String, int> statistics(List<Map<String, dynamic>> plan) {
    final errors = StudyPlan.validate(plan);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final completed = plan.where((t) => t['done'] == true).length;
    final overdue = plan.where((t) {
      if (t['done'] == true) return false;
      final date = DateTime.parse(t['date'] as String);
      final today = DateTime.now();
      return date.isBefore(DateTime(today.year, today.month, today.day));
    }).length;
    return {
      'total': plan.length,
      'completed': completed,
      'remaining': plan.length - completed,
      'overdue': overdue
    };
  }
}
