import '../learning/spaced_review.dart';
import 'notification_preferences.dart';

/// Computes the next daily reminder for questions already due or due soon.
/// The caller should resynchronize after grading and when opening the planner.
class ReviewNotificationSchedule {
  static const notificationId = 20260317;

  static DateTime? next({
    required List<Map<String, dynamic>> questions,
    required List<Map<String, dynamic>> states,
    required DateTime now,
    required Map<String, dynamic> preferences,
  }) {
    final prefs = NotificationPreferences.normalize(preferences);
    if (prefs['review'] != true || questions.isEmpty) return null;
    final byId = {for (final state in states) state['id']?.toString(): state};
    DateTime? earliest;
    for (final question in questions) {
      final state = byId[SpacedReview.questionKey(question)];
      final due = SpacedReview.parseDate(state?['nextDue']) ?? now;
      if (earliest == null || due.isBefore(earliest)) earliest = due;
    }
    if (earliest == null) return null;
    var day = DateTime(now.year, now.month, now.day, prefs['reviewHour'] as int,
        prefs['reviewMinute'] as int);
    if (!day.isAfter(now)) day = day.add(const Duration(days: 1));
    for (var i = 0; i < 90; i++) {
      final adjusted = NotificationPreferences.applyQuietHours(day, prefs);
      if (adjusted.isAfter(now) && !adjusted.isBefore(earliest)) {
        return adjusted;
      }
      day = day.add(const Duration(days: 1));
    }
    return null;
  }
}
