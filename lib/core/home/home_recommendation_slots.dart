import '../calendar/academic_calendar.dart';
import 'recommendation_study_windows.dart';
import '../learning/day_plan_schedule.dart';
import '../learning/study_duration.dart';

/// Deterministic, read-only recommendations. Date-only tasks never reserve
/// invented hours; academic recurring appointments are expanded in UTC.
class HomeRecommendationSlots {
  static List<DateTime> suggest({
    required List<Map<String, dynamic>> tasks,
    required DateTime now,
    required int durationSeconds,
    List<Map<String, dynamic>> calendarEvents = const [],
    int? dailyCapacityMinutes,
    int days = 7,
    int openingHour = 8,
    int closingHour = 21,
    int stepMinutes = 30,
    int limit = 8,
    Set<int> blockedWeekdays = const {},
    Object? weekdayWindows,
    Object? dateExceptions,
    DateTime? exactCandidate,
  }) {
    if (durationSeconds < 60 ||
        durationSeconds > 28800 ||
        days < 1 ||
        days > 31 ||
        openingHour < 0 ||
        closingHour > 24 ||
        openingHour >= closingHour ||
        stepMinutes < 1 ||
        stepMinutes > 120 ||
        limit < 1 ||
        limit > 1000 ||
        blockedWeekdays.any((day) => day < 1 || day > 7) ||
        (dailyCapacityMinutes != null &&
            (dailyCapacityMinutes < 1 || dailyCapacityMinutes > 1440))) {
      throw ArgumentError('Invalid scheduling bounds');
    }
    final occupied = <({DateTime start, DateTime end})>[];
    final plannedByDay = <String, int>{};
    String dayKey(DateTime value) =>
        '${value.year}-${value.month}-${value.day}';
    for (final task in tasks) {
      if (task['done'] == true) continue;
      final seconds = StudyDuration.seconds(task);
      final start = DayPlanSchedule.start(task);
      if (start != null && seconds > 0 && seconds <= 28800) {
        occupied
            .add((start: start, end: start.add(Duration(seconds: seconds))));
      }
      final rawDate = task['date']?.toString();
      final taskDay = rawDate == null ? null : DateTime.tryParse(rawDate);
      if (taskDay != null && seconds > 0) {
        final key = dayKey(taskDay);
        plannedByDay[key] = (plannedByDay[key] ?? 0) + seconds;
      }
    }
    if (calendarEvents.isNotEmpty) {
      final from = DateTime(now.year, now.month, now.day);
      final until = DateTime(now.year, now.month, now.day + days + 1);
      for (final event
          in AcademicCalendar.occurrences(calendarEvents, from, until)) {
        if (event['status'] == 'done') continue;
        final start =
            DateTime.tryParse(event['instanceStartUtc']?.toString() ?? '');
        final end =
            DateTime.tryParse(event['instanceEndUtc']?.toString() ?? '');
        if (start != null && end != null && end.isAfter(start)) {
          occupied.add((start: start, end: end));
        }
      }
    }
    final result = <DateTime>[];
    for (var day = 0; day < days && result.length < limit; day++) {
      final date = DateTime(now.year, now.month, now.day + day);
      final dateKey =
          '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';
      if (blockedWeekdays.contains(date.weekday) &&
          !RecommendationStudyWindows.normalizeExceptions(dateExceptions)
              .containsKey(dateKey)) {
        continue;
      }
      if (dailyCapacityMinutes != null &&
          (plannedByDay[dayKey(date)] ?? 0) + durationSeconds >
              dailyCapacityMinutes * 60) {
        continue;
      }
      final periods = RecommendationStudyWindows.periods(date, weekdayWindows,
          exceptions: dateExceptions,
          defaultOpeningHour: openingHour,
          defaultClosingHour: closingHour);
      for (final window in periods) {
        final close = DateTime(date.year, date.month, date.day,
            window['end']! ~/ 60, window['end']! % 60);
        for (var minute = window['start']!;
            minute < window['end']! && result.length < limit;
            minute += stepMinutes) {
          final candidate = DateTime(
              date.year, date.month, date.day, minute ~/ 60, minute % 60);
          if (exactCandidate != null &&
              !candidate.isAtSameMomentAs(exactCandidate)) {
            continue;
          }
          if (candidate.isBefore(now)) continue;
          final end = candidate.add(Duration(seconds: durationSeconds));
          if (end.isAfter(close)) continue;
          if (occupied.any((slot) =>
              candidate.isBefore(slot.end) && end.isAfter(slot.start))) {
            continue;
          }
          result.add(candidate);
        }
      }
    }
    return result;
  }

  /// Rechecks the selected slot against the latest plan and calendar state.
  static bool isAvailable(
      {required DateTime at,
      required DateTime now,
      required int durationSeconds,
      required List<Map<String, dynamic>> tasks,
      List<Map<String, dynamic>> calendarEvents = const [],
      int? dailyCapacityMinutes,
      int openingHour = 8,
      int closingHour = 21,
      Set<int> blockedWeekdays = const {},
      Object? weekdayWindows,
      Object? dateExceptions}) {
    if (!at.isAfter(now) ||
        at.second != 0 ||
        at.millisecond != 0 ||
        at.microsecond != 0) {
      return false;
    }
    // Check the exact selected minute; never truncate the search to the first
    // hundred suggestions, which could silently reject valid evening slots.
    return suggest(
            tasks: tasks,
            now: DateTime(at.year, at.month, at.day).isAfter(now)
                ? DateTime(at.year, at.month, at.day)
                : now,
            durationSeconds: durationSeconds,
            calendarEvents: calendarEvents,
            dailyCapacityMinutes: dailyCapacityMinutes,
            days: 1,
            openingHour: openingHour,
            closingHour: closingHour,
            blockedWeekdays: blockedWeekdays,
            weekdayWindows: weekdayWindows,
            dateExceptions: dateExceptions,
            stepMinutes: 1,
            limit: 1,
            exactCandidate: at)
        .isNotEmpty;
  }
}
