import '../learning/study_planner.dart';
import 'reminder_schedule.dart';

/// Pure notification policy: categories, quiet hours and next scheduled alerts.
class NotificationPolicy {
  static bool inQuietHours(DateTime at, int startHour, int endHour) {
    if (startHour == endHour) return false;
    final hour = at.hour;
    return startHour < endHour
        ? hour >= startHour && hour < endHour
        : hour >= startHour || hour < endHour;
  }

  /// Postpone a quiet-hours alert to the end of quiet hours; never notify after
  /// the study session starts. Returns null if the alert cannot be delivered.
  static DateTime? studyAlert(
    Map<String, dynamic> session,
    DateTime now, {
    required bool enabled,
    required int minutesBefore,
    required int quietStart,
    required int quietEnd,
  }) {
    if (!enabled) return null;
    final original = ReminderSchedule.scheduledAt(session, minutesBefore, now);
    if (original == null) return null;
    if (!inQuietHours(original, quietStart, quietEnd)) return original;
    var next = DateTime(original.year, original.month, original.day, quietEnd);
    if (!next.isAfter(original)) next = next.add(const Duration(days: 1));
    final starts = StudyPlanner.parseTime(session['startsAt'])!;
    return next.isBefore(starts) && next.isAfter(now) ? next : null;
  }

  static List<MapEntry<Map<String, dynamic>, DateTime>> upcoming(
    List<Map<String, dynamic>> sessions,
    DateTime now, {
    required bool enabled,
    required int minutesBefore,
    required int quietStart,
    required int quietEnd,
  }) {
    final result = <MapEntry<Map<String, dynamic>, DateTime>>[];
    for (final session in sessions) {
      final at = studyAlert(session, now,
          enabled: enabled,
          minutesBefore: minutesBefore,
          quietStart: quietStart,
          quietEnd: quietEnd);
      if (at != null) result.add(MapEntry(session, at));
    }
    result.sort((a, b) => a.value.compareTo(b.value));
    return result;
  }
}
