import 'home_hub.dart';

/// Date-scoped actual source counts. Due dates are not completion timestamps,
/// and self-assessments must not be presented as independently verified mastery.
class HomeMetricsTrends {
  static Map<String, int> window({
    required List<Map<String, dynamic>> tasks,
    required List<Map<String, dynamic>> assessments,
    required DateTime now,
    required int days,
    String? subject,
    bool previous = false,
  }) {
    if (days != 7 && days != 30) {
      throw const FormatException(
          'Only 7 and 30-day comparisons are supported');
    }
    final today = DateTime(now.year, now.month, now.day);
    // Use local calendar dates rather than 24-hour duration subtraction:
    // otherwise DST changes can shift the boundary by one hour.
    final end = DateTime(
        today.year, today.month, today.day + 1 - (previous ? days : 0));
    final start = DateTime(end.year, end.month, end.day - days);
    bool within(DateTime? date) =>
        date != null &&
        !date.isBefore(start) &&
        date.isBefore(end) &&
        !date.isAfter(now);
    // The due-date count is calendar-based (including today), not capped at
    // the current time. It is deliberately distinct from finished events.
    bool dueWithin(DateTime? date) =>
        date != null && !date.isBefore(start) && date.isBefore(end);
    DateTime? when(Object? text) =>
        DateTime.tryParse(text?.toString() ?? '')?.toLocal();
    var due = 0, completed = 0, selfTests = 0;
    for (final task in tasks) {
      if (dueWithin(HomeHub.validDate(task['date']))) due++;
      if (task['done'] == true && within(when(task['completedAt']))) {
        completed++;
      }
    }
    for (final record in assessments) {
      if (subject != null &&
          (record['bySubject'] is! Map ||
              !(record['bySubject'] as Map).containsKey(subject))) {
        continue;
      }
      if (within(when(record['completedAt']))) selfTests++;
    }
    return {'due': due, 'completed': completed, 'selfAssessments': selfTests};
  }
}
