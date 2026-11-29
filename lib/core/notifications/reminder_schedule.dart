import '../learning/study_planner.dart';
import '../learning/study_duration.dart';
import '../projects/project_schedule.dart';
import 'review_notification_schedule.dart';
import 'notification_preferences.dart';

/// Pure, platform-independent calculation of future reminders.
class ReminderSchedule {
  static DateTime? scheduledAt(
      Map<String, dynamic> session, int minutesBefore, DateTime now,
      {Map<String, dynamic>? preferences, int? secondsBefore}) {
    if (!StudyPlanner.validSession(session) ||
        session['done'] == true ||
        session['reminderEnabled'] == false) {
      return null;
    }
    // An individual session may override the calendar-wide lead time.
    final override = session['reminderMinutesBefore'];
    if (override != null &&
        (override is! int || override < 0 || override > 480)) {
      return null;
    }
    if (override is int) {
      minutesBefore = override;
      secondsBefore = null;
    }
    if (secondsBefore == null && (minutesBefore < 0 || minutesBefore > 480)) {
      return null;
    }
    final leadSeconds = secondsBefore ?? minutesBefore * 60;
    if (leadSeconds < 0 || leadSeconds > 86400) return null;
    final start = StudyPlanner.parseTime(session['startsAt'])!;
    final at = start.subtract(Duration(seconds: leadSeconds));
    final prefs = NotificationPreferences.normalize(preferences);
    final category = session['category'] == 'exam' ? 'exam' : 'study';
    if (prefs[category] != true) return null;
    final adjusted = NotificationPreferences.applyQuietHours(at, prefs);
    // Do not notify after the study session has ended.
    final end = start.add(Duration(
        seconds:
            StudyDuration.seconds(session, minutesKey: 'durationMinutes')));
    return adjusted.isAfter(now) && adjusted.isBefore(end) ? adjusted : null;
  }

  /// Multiple reminders for a single session. Legacy records still use the
  /// existing one-reminder override; no data migration is required.
  static List<int> reminderLeads(
      Map<String, dynamic> session, int defaultMinutes) {
    if (session['reminderEnabled'] == false) return const [];
    final raw = session['reminderLeadsMinutes'];
    if (raw == null) {
      final legacy = session['reminderMinutesBefore'];
      final value = legacy is int ? legacy : defaultMinutes;
      return value >= 0 && value <= 480 ? [value] : const [];
    }
    if (raw is! List ||
        raw.isEmpty ||
        raw.length > 5 ||
        raw.any((v) => v is! int || v < 0 || v > 480)) {
      return const [];
    }
    return raw.cast<int>().toSet().toList()..sort((a, b) => b.compareTo(a));
  }

  static List<DateTime> scheduledTimes(
      Map<String, dynamic> session, int defaultMinutes, DateTime now,
      {Map<String, dynamic>? preferences}) {
    final times = <DateTime>[];
    for (final lead in reminderLeads(session, defaultMinutes)) {
      final copy = Map<String, dynamic>.from(session)
        ..remove('reminderMinutesBefore');
      final when = scheduledAt(copy, lead, now, preferences: preferences);
      if (when != null && !times.contains(when)) times.add(when);
    }
    return times..sort();
  }

  /// Slot zero preserves the historical ID. Additional slots use distinct
  /// stable identities, allowing all alarms to be cancelled on resync.
  static int notificationIdForSlot(Object? id, int slot) => slot == 0
      ? notificationId(id)
      : notificationId('${id}_reminder_slot_$slot');

  /// Lowest ID a study reminder may use. Project deadline reminders use
  /// 40000000 to 40000059 and the review reminder uses 20260317, so study IDs
  /// start above both and cannot cancel or replace them.
  static const minNotificationId = 100000000;

  /// The ID formula used before [minNotificationId]. Kept only so that reminders
  /// scheduled by an older version can still be cancelled.
  static int legacyNotificationId(Object? id) {
    var hash = 0x811c9dc5;
    for (final unit in (id?.toString() ?? '').codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    return hash & 0x7fffffff;
  }

  /// True for IDs owned by project deadlines or the review reminder.
  static bool isReservedId(int id) =>
      id == ReviewNotificationSchedule.notificationId ||
      (id >= ProjectSchedule.reminderIdBase &&
          id < ProjectSchedule.reminderIdBase + ProjectSchedule.maxReminders);

  static int notificationId(Object? id) {
    // Stable FNV-1a hash of the stored session ID, mapped into
    // [minNotificationId, 2147483647] so it stays a 31-bit positive integer.
    var hash = 0x811c9dc5;
    for (final unit in (id?.toString() ?? '').codeUnits) {
      hash = ((hash ^ unit) * 0x01000193) & 0xffffffff;
    }
    final span = 0x7fffffff - minNotificationId + 1;
    return minNotificationId + ((hash & 0x7fffffff) % span);
  }
}
