import '../home/home_hub.dart';
import 'study_planner.dart';
import 'study_duration.dart';

/// Moving planner sessions on the day timeline, and comparing today's planned task minutes
/// with the minutes recorded by the focus timer. Pure functions: nothing is stored here.
class DayTimeline {
  /// One drag step moves a session by this many minutes.
  static const stepMinutes = 15;

  static bool _sameDay(DateTime a, DateTime b) =>
      HomeHub.day(a) == HomeHub.day(b);

  /// Moves the session identified by [ref] by [steps] quarter-hours.
  /// A session with an id is matched by id. A legacy session without one is matched by its exact
  /// start time and title, and gets a new id when it is moved, so it can be matched next time.
  /// The session must stay on its own local day, must not move into the past, and must keep a valid shape.
  static List<Map<String, dynamic>> moveSession(
      List<Map<String, dynamic>> sessions,
      Map<String, dynamic> ref,
      int steps,
      DateTime now) {
    if (steps == 0) throw const FormatException('No change to apply');
    final refId = ref['id']?.toString() ?? '';
    final matches = <int>[
      for (var i = 0; i < sessions.length; i++)
        if (refId.isNotEmpty
            ? sessions[i]['id']?.toString() == refId
            : (sessions[i]['id']?.toString() ?? '').isEmpty &&
                sessions[i]['startsAt'] == ref['startsAt'] &&
                sessions[i]['title'] == ref['title'])
          i,
    ];
    if (matches.isEmpty) throw const FormatException('Session not found');
    if (matches.length > 1) {
      throw const FormatException(
          'Session is ambiguous; edit it in the planner');
    }
    final index = matches.single;
    final session = sessions[index];
    if (!StudyPlanner.validSession(session)) {
      throw const FormatException('Invalid session');
    }
    final start = StudyPlanner.parseTime(session['startsAt'])!.toLocal();
    final next = start.add(Duration(minutes: steps * stepMinutes));
    if (!_sameDay(start, next)) {
      throw const FormatException('A session cannot move to another day');
    }
    if (next.isBefore(now)) {
      throw const FormatException('A session cannot move into the past');
    }
    final copy = sessions.map((s) => Map<String, dynamic>.from(s)).toList();
    copy[index]['startsAt'] = next.toIso8601String();
    if ((copy[index]['id']?.toString() ?? '').isEmpty) {
      copy[index]['id'] = DateTime.now().microsecondsSinceEpoch.toString();
    }
    return copy;
  }

  /// Puts high-priority sessions first on an exam day. Within each group the time order is kept.
  static List<Map<String, dynamic>> prioritizeForExam(
      List<Map<String, dynamic>> agenda) {
    final high = agenda.where((s) => s['priority'] == 'high');
    final rest = agenda.where((s) => s['priority'] != 'high');
    return [...high, ...rest];
  }

  /// True when the session with [id] overlaps another valid, unfinished session on the same local day.
  static bool overlaps(List<Map<String, dynamic>> sessions, String id) {
    final target = sessions.where((s) => s['id']?.toString() == id);
    if (target.isEmpty || !StudyPlanner.validSession(target.first)) {
      return false;
    }
    final start = StudyPlanner.parseTime(target.first['startsAt'])!.toLocal();
    final end = start.add(Duration(
        seconds: StudyDuration.seconds(target.first,
            minutesKey: 'durationMinutes')));
    for (final other in sessions) {
      if (other['id']?.toString() == id ||
          other['done'] == true ||
          !StudyPlanner.validSession(other)) {
        continue;
      }
      final otherStart = StudyPlanner.parseTime(other['startsAt'])!.toLocal();
      if (!_sameDay(start, otherStart)) continue;
      final otherEnd = otherStart.add(Duration(
          seconds:
              StudyDuration.seconds(other, minutesKey: 'durationMinutes')));
      if (otherStart.isBefore(end) && start.isBefore(otherEnd)) return true;
    }
    return false;
  }

  /// Today's planned tasks with planned minutes and minutes recorded by the focus timer for each task.
  /// Only focus records that ended today count toward the actual minutes.
  static List<Map<String, dynamic>> taskTimes(List<Map<String, dynamic>> tasks,
      List<Map<String, dynamic>> focusHistory, DateTime now) {
    final today = HomeHub.day(now);
    final rows = <Map<String, dynamic>>[];
    for (final task in tasks) {
      if (task['date'] != today) continue;
      final id = task['id']?.toString() ?? '';
      final plannedSeconds = StudyDuration.seconds(task);
      final planned = StudyDuration.roundedMinutes(plannedSeconds);
      var seconds = 0;
      final sources = <Map<String, dynamic>>[];
      for (final record in focusHistory) {
        if (record['taskId']?.toString() != id) continue;
        final endedAt =
            DateTime.tryParse(record['endedAt']?.toString() ?? '')?.toLocal();
        if (endedAt == null || HomeHub.day(endedAt) != today) continue;
        final recorded = record['seconds'];
        if (recorded is! int || recorded < 0) continue;
        seconds += recorded;
        sources.add(record);
      }
      rows.add({
        'id': id,
        'title': task['title']?.toString() ?? 'مهمة',
        'plannedMinutes': planned,
        'plannedSeconds': plannedSeconds,
        'actualMinutes': StudyDuration.roundedMinutes(seconds),
        'actualSeconds': seconds,
        'sources': sources,
      });
    }
    return rows;
  }
}
