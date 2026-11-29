import '../calendar/academic_calendar.dart';
import '../learning/study_plan.dart';
import '../learning/study_duration.dart';
import '../learning/study_planner.dart';
import 'home_hub.dart';

class HomeTimelineProposal {
  const HomeTimelineProposal(
      {required this.sessions,
      required this.conflictTitles,
      required this.created});
  final List<Map<String, dynamic>> sessions;
  final List<String> conflictTitles;
  final bool created;
}

/// Builds a *proposal* for scheduling a task. The UI must obtain explicit
/// consent; the caller must then persist with optimistic checks. No reminders
/// are scheduled by this pure model.
class HomeTimelinePlan {
  static HomeTimelineProposal propose({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> sessions,
    required List<Map<String, dynamic>> calendar,
    required String taskId,
    required DateTime startsAt,
  }) {
    if (StudyPlan.validate(tasks).isNotEmpty ||
        sessions.any((row) => !StudyPlanner.validSession(row)) ||
        AcademicCalendar.validate(calendar).isNotEmpty) {
      throw const FormatException('Invalid timeline source');
    }
    final matchingTasks = tasks.where((e) => e['id'] == taskId).toList();
    if (matchingTasks.length != 1) {
      throw const FormatException('Unknown task');
    }
    final task = matchingTasks.single;
    final start = startsAt.toLocal();
    if (task['done'] == true || task['date'] != HomeHub.day(start)) {
      throw const FormatException(
          'Task must be unfinished and scheduled for this day');
    }
    final sessionIds = <String>{};
    if (sessions.any((s) =>
        s['id'] is! String ||
        (s['id'] as String).isEmpty ||
        !sessionIds.add(s['id'] as String))) {
      throw const FormatException('Ambiguous session identifiers');
    }
    final linked = sessions
        .where((s) => s['sourcePlanId'] == taskId && s['done'] != true)
        .toList();
    if (linked.length > 1) {
      throw const FormatException('Multiple editable sessions for task');
    }
    final end = start.add(Duration(seconds: StudyDuration.seconds(task)));
    final conflicts = <String>[];
    for (final session in sessions) {
      if (session['done'] == true ||
          (linked.isNotEmpty && session['id'] == linked.single['id'])) {
        continue;
      }
      final existingStart = StudyPlanner.parseTime(session['startsAt'])!;
      final existingEnd = existingStart.add(Duration(
          seconds:
              StudyDuration.seconds(session, minutesKey: 'durationMinutes')));
      if (start.isBefore(existingEnd) && existingStart.isBefore(end)) {
        conflicts.add(session['title']?.toString() ?? 'جلسة دراسية');
      }
    }
    final startOfDay = DateTime(start.year, start.month, start.day);
    final nextDay = DateTime(start.year, start.month, start.day + 2);
    for (final event
        in AcademicCalendar.occurrences(calendar, startOfDay, nextDay)) {
      final eventStart = DateTime.parse(event['instanceStartUtc'] as String);
      final eventEnd = DateTime.parse(event['instanceEndUtc'] as String);
      if (start.isBefore(eventEnd) && eventStart.isBefore(end)) {
        conflicts.add(event['title']?.toString() ?? 'موعد أكاديمي');
      }
    }
    final next = sessions.map((e) => Map<String, dynamic>.from(e)).toList();
    final created = linked.isEmpty;
    if (created) {
      // Preserve the user's task ID verbatim as a reference, and generate an
      // independent session ID that will not collide with existing sessions.
      final base = 'home_${DateTime.now().toUtc().microsecondsSinceEpoch}';
      var index = 0;
      var newId = '${base}_$index';
      final ids = {for (final e in sessions) e['id']?.toString()};
      while (ids.contains(newId)) {
        index++;
        newId = '${base}_$index';
      }
      next.add(<String, dynamic>{
        'id': newId,
        'sourcePlanId': taskId,
        'title': task['title'],
        'startsAt': start.toIso8601String(),
        'durationMinutes':
            StudyDuration.roundedMinutes(StudyDuration.seconds(task)),
        'durationSeconds': StudyDuration.seconds(task),
        'priority': 'normal',
        'done': false,
      });
    } else {
      final id = linked.single['id'];
      final idx = next.indexWhere((s) => s['id'] == id);
      next[idx]['startsAt'] = start.toIso8601String();
    }
    if (next.any((s) => !StudyPlanner.validSession(s))) {
      throw const FormatException('Invalid proposed session');
    }
    return HomeTimelineProposal(
        sessions: next,
        conflictTitles: conflicts.toSet().toList(),
        created: created);
  }
}
