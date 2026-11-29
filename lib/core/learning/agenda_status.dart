import 'study_duration.dart';

/// Task state of a planned session, from its planned time window only.
/// Unfinished sessions are "upcoming" (not started), "now" (inside its window) or "late" (window passed).
/// Completed work is never in the agenda, so no state is guessed from it.
class AgendaStatus {
  static const values = ['upcoming', 'now', 'late'];

  static String at(Map<String, dynamic> session, DateTime now) {
    final start =
        DateTime.tryParse(session['startsAt']?.toString() ?? '')?.toUtc();
    if (start == null) return 'upcoming';
    final end = start.add(Duration(
        seconds:
            StudyDuration.seconds(session, minutesKey: 'durationMinutes')));
    final instant = now.toUtc();
    if (instant.isBefore(start)) return 'upcoming';
    if (instant.isBefore(end)) return 'now';
    return 'late';
  }
}
