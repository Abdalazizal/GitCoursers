import 'study_planner.dart';
import 'study_duration.dart';

/// Today's valid, unfinished planner sessions ordered by start time.
/// Sessions whose time ranges overlap are flagged on both sides.
class TodayAgenda {
  /// [dayOffset] 0 is today, 1 is tomorrow, and so on.
  static List<Map<String, dynamic>> build(
      List<Map<String, dynamic>> sessions, DateTime now,
      {int dayOffset = 0}) {
    final day =
        DateTime(now.year, now.month, now.day).add(Duration(days: dayOffset));
    final tomorrow = day.add(const Duration(days: 1));
    final items = <Map<String, dynamic>>[];
    for (final session in sessions) {
      if (!StudyPlanner.validSession(session) || session['done'] == true) {
        continue;
      }
      final start = StudyPlanner.parseTime(session['startsAt'])!;
      if (start.isBefore(day) || !start.isBefore(tomorrow)) continue;
      items.add({...session, 'conflict': false});
    }
    items.sort((a, b) => StudyPlanner.parseTime(a['startsAt'])!
        .compareTo(StudyPlanner.parseTime(b['startsAt'])!));
    for (var i = 0; i < items.length; i++) {
      final startI = StudyPlanner.parseTime(items[i]['startsAt'])!;
      final endI = startI.add(Duration(
          seconds:
              StudyDuration.seconds(items[i], minutesKey: 'durationMinutes')));
      for (var j = i + 1; j < items.length; j++) {
        final startJ = StudyPlanner.parseTime(items[j]['startsAt'])!;
        if (startJ.isBefore(endI)) {
          items[i]['conflict'] = true;
          items[j]['conflict'] = true;
        }
      }
    }
    return items;
  }
}
