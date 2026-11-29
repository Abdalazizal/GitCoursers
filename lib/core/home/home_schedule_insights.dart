import '../learning/study_planner.dart';
import '../learning/study_duration.dart';
import 'home_hub.dart';

/// Read-only conflict detector for saved one-off planner sessions.
/// Does not reschedule anything without user confirmation.
class HomeScheduleInsights {
  static List<Map<String, dynamic>> conflicts(
      List<Map<String, dynamic>> sessions, DateTime day) {
    final today = HomeHub.day(day);
    final items = <Map<String, dynamic>>[];
    for (final session in sessions) {
      if (!StudyPlanner.validSession(session) || session['done'] == true) {
        continue;
      }
      final start = StudyPlanner.parseTime(session['startsAt'])?.toLocal();
      if (start == null || HomeHub.day(start) != today) continue;
      final end = start.add(Duration(
          seconds:
              StudyDuration.seconds(session, minutesKey: 'durationMinutes')));
      items.add({
        'id': session['id'],
        'title': session['title'],
        'start': start,
        'end': end
      });
    }
    items.sort(
        (a, b) => (a['start'] as DateTime).compareTo(b['start'] as DateTime));
    final result = <Map<String, dynamic>>[];
    final seen = <String>{};
    for (var i = 0; i < items.length; i++) {
      for (var j = i + 1; j < items.length; j++) {
        final first = items[i], second = items[j];
        if (!(second['start'] as DateTime).isBefore(first['end'] as DateTime)) {
          break;
        }
        final key = '${first['id']}|${second['id']}';
        if (!seen.add(key)) continue;
        result.add({
          'firstId': first['id'],
          'secondId': second['id'],
          'firstTitle': first['title'],
          'secondTitle': second['title'],
          'start': second['start'].toString(),
          'end': (first['end'] as DateTime).isBefore(second['end'] as DateTime)
              ? first['end'].toString()
              : second['end'].toString(),
        });
      }
    }
    return result;
  }
}
