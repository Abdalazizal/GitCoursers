import '../learning/study_plan.dart';
import '../learning/study_duration.dart';
import '../learning/day_plan_schedule.dart';
import 'home_hub.dart';

/// Pure edits of existing study-plan records. Never changes an ID or marks a
/// learning outcome as mastered. Persistence and calendar synchronization are
/// handled by HomePlanCoordinator, not by this helper.
class HomeTaskActions {
  static List<Map<String, dynamic>> edit(
      List<Map<String, dynamic>> tasks, String id,
      {required String title,
      required int minutes,
      required DateTime date,
      int? durationSeconds}) {
    final name = title.trim();
    final exact = durationSeconds ?? minutes * 60;
    if (id.isEmpty ||
        name.isEmpty ||
        name.length > 120 ||
        minutes < 1 ||
        minutes > 480 ||
        exact < 1 ||
        exact > 28800 ||
        minutes != StudyDuration.roundedMinutes(exact) ||
        HomeHub.validDate(HomeHub.day(date)) == null) {
      throw const FormatException('Invalid task edit');
    }
    final index = tasks.indexWhere((e) => e['id'] == id);
    if (index < 0) throw const FormatException('Unknown task');
    final edited = tasks.map((e) => Map<String, dynamic>.from(e)).toList();
    edited[index] = {
      ...edited[index],
      'title': name,
      'minutes': minutes,
      'durationSeconds': exact,
      'date': HomeHub.day(date)
    };
    final issues = StudyPlan.validate(edited);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return edited;
  }

  /// Moves an unfinished task to a later day and records a deliberate reason.
  /// The ID never changes, so the task cannot be duplicated by postponing it.
  static List<Map<String, dynamic>> postpone(
      List<Map<String, dynamic>> tasks, String id,
      {required DateTime to, required DateTime now, required String reason}) {
    final cause = reason.trim();
    if (id.isEmpty || cause.isEmpty || cause.length > 120) {
      throw const FormatException('A postponement needs a reason');
    }
    final targetDay = HomeHub.day(to);
    if (HomeHub.validDate(targetDay) == null ||
        targetDay.compareTo(HomeHub.day(now)) <= 0) {
      throw const FormatException('Postpone to a later day');
    }
    final index = tasks.indexWhere((e) => e['id'] == id);
    if (index < 0) throw const FormatException('Unknown task');
    final original = tasks[index];
    if (original['done'] == true) {
      throw const FormatException('Only an unfinished task can be postponed');
    }
    final edited = tasks.map((e) => Map<String, dynamic>.from(e)).toList();
    edited[index] = {
      ...original, 'date': targetDay,
      // Canonical local 'YYYY-MM-DDTHH:MM:00' form required by StudyPlan.
      // toIso8601String() appends milliseconds and was always rejected.
      if (original['startAt'] != null) 'startAt': DayPlanSchedule.encode(to),
      'postponedFrom': original['postponedFrom'] ?? original['date'],
      'postponeReason': cause
    };
    final issues = StudyPlan.validate(edited);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return edited;
  }

  /// Splits an unfinished task into two manageable tasks. The new item is a
  /// manually managed task, not a second completion of the linked lesson.
  /// A linked calendar event may be shortened by PlanSessionSync when it has
  /// not been edited independently by the user.
  static List<Map<String, dynamic>> split(
      List<Map<String, dynamic>> tasks, String id,
      {required String newId, required int firstMinutes, int? firstSeconds}) {
    if (newId.isEmpty || tasks.any((e) => e['id'] == newId)) {
      throw const FormatException('Duplicate task identifier');
    }
    final index = tasks.indexWhere((e) => e['id'] == id);
    if (index < 0 || tasks[index]['done'] == true) {
      throw const FormatException('Only an unfinished task can be split');
    }
    final original = tasks[index];
    final totalSeconds = StudyDuration.seconds(original);
    final first = firstSeconds ?? firstMinutes * 60;
    if (first < 1 ||
        first >= totalSeconds ||
        (firstSeconds == null &&
            (firstMinutes < 5 || totalSeconds - first < 300))) {
      throw const FormatException('Invalid study split duration');
    }
    final edited = tasks.map((e) => Map<String, dynamic>.from(e)).toList();
    edited[index]['minutes'] = StudyDuration.roundedMinutes(first);
    edited[index]['durationSeconds'] = first;
    edited.insert(index + 1, <String, dynamic>{
      'id': newId,
      'nodeId': 'manual:$newId',
      'title':
          '${(original['title']?.toString() ?? 'مهمة').substring(0, (original['title']?.toString() ?? 'مهمة').length.clamp(0, 100).toInt())} — الجزء الثاني',
      'date': original['date'],
      'minutes': StudyDuration.roundedMinutes(totalSeconds - first),
      'durationSeconds': totalSeconds - first,
      'done': false,
      'source': 'home_split_task',
      'splitFromId': id,
    });
    final issues = StudyPlan.validate(edited);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return edited;
  }
}
