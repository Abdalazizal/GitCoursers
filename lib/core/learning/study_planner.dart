import 'study_duration.dart';

/// Local study sessions and in-app reminders. No background delivery is claimed.
class StudyPlanner {
  static const sessionsKey = 'stage3_planner_sessions';
  static const settingsKey = 'stage3_planner_settings';

  static DateTime? parseTime(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '');

  static bool validSession(Map<String, dynamic> item) {
    final start = parseTime(item['startsAt']);
    final duration = item['durationMinutes'];
    final exact = item['durationSeconds'];
    // Legacy minute-only records remain valid; new records may be seconds-only.
    final validLegacy = duration == null ||
        (duration is int && duration >= 1 && duration <= 480);
    final seconds = StudyDuration.seconds(item, minutesKey: 'durationMinutes');
    return (exact == null ||
            (exact is int &&
                exact >= 1 &&
                exact <= 28800 &&
                (duration == null ||
                    duration == StudyDuration.roundedMinutes(exact)))) &&
        seconds >= 1 &&
        seconds <= 28800 &&
        (item['title']?.toString().trim().isNotEmpty ?? false) &&
        start != null &&
        validLegacy &&
        ['low', 'normal', 'high'].contains(item['priority']);
  }

  static List<Map<String, dynamic>> upcoming(
      List<Map<String, dynamic>> items, DateTime now,
      {int days = 7}) {
    final end = now.add(Duration(days: days));
    final result = items.where((item) {
      final start = parseTime(item['startsAt']);
      return validSession(item) &&
          item['done'] != true &&
          start != null &&
          !start.isBefore(now) &&
          !start.isAfter(end);
    }).toList();
    result.sort((a, b) =>
        parseTime(a['startsAt'])!.compareTo(parseTime(b['startsAt'])!));
    return result;
  }

  static List<Map<String, dynamic>> reminders(
      List<Map<String, dynamic>> items, DateTime now,
      {bool enabled = true, int minutesBefore = 15, int? secondsBefore}) {
    if (!enabled) return [];
    final leadSeconds = secondsBefore ?? minutesBefore * 60;
    if (leadSeconds < 0) {
      throw const FormatException('Invalid reminder lead time');
    }
    return items.where((item) {
      if (!validSession(item) || item['done'] == true) return false;
      final start = parseTime(item['startsAt'])!;
      return !now.isBefore(start.subtract(Duration(seconds: leadSeconds))) &&
          !now.isAfter(start.add(Duration(
              seconds:
                  StudyDuration.seconds(item, minutesKey: 'durationMinutes'))));
    }).toList()
      ..sort((a, b) =>
          parseTime(a['startsAt'])!.compareTo(parseTime(b['startsAt'])!));
  }
}
