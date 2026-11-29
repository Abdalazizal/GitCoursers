import '../export/safe_csv.dart';
import 'recurring_sessions.dart';
import 'study_planner.dart';

/// Local-only calendar reports. Counts completed one-off sessions as well as
/// per-occurrence completions of recurring series.
class StudyReports {
  static Map<String, int> calendar(
      List<Map<String, dynamic>> sessions, DateTime from, DateTime until) {
    final active = RecurringSessions.expand(sessions, from, until).length;
    var completed = 0;
    var cancelled = 0;
    for (final session in sessions) {
      if (!StudyPlanner.validSession(session)) continue;
      final repeat = session['repeat']?.toString() ?? 'none';
      if (repeat != 'daily' && repeat != 'weekly') {
        final date = StudyPlanner.parseTime(session['startsAt']);
        if (date == null || date.isBefore(from) || date.isAfter(until)) {
          continue;
        }
        if (session['done'] == true) completed++;
        if (session['cancelled'] == true) cancelled++;
      }
    }
    for (final entry in RecurringSessions.archived(sessions)) {
      final date = StudyPlanner.parseTime(entry['startsAt']);
      if (date == null || date.isBefore(from) || date.isAfter(until)) continue;
      if (entry['done'] == true) completed++;
      if (entry['cancelled'] == true) cancelled++;
    }
    final pending = active;
    final scheduled = pending + completed + cancelled;
    return {
      'scheduled': scheduled,
      'completed': completed,
      'cancelled': cancelled,
      'pending': pending
    };
  }

  static String csv(
      {required DateTime from,
      required DateTime until,
      required Map<String, int> calendar,
      required int dueReviews,
      required int pendingGoals,
      double? averageScore}) {
    String escape(String value) => SafeCsv.cell(value);
    final rows = <List<String>>[
      ['metric', 'value'],
      ['period_start', from.toIso8601String()],
      ['period_end', until.toIso8601String()],
      ...['scheduled', 'completed', 'cancelled', 'pending']
          .map((key) => ['sessions_$key', '${calendar[key] ?? 0}']),
      ['due_reviews_at_export', '$dueReviews'],
      ['pending_goals_at_export', '$pendingGoals'],
      [
        'recent_assessment_average_percent',
        averageScore?.toStringAsFixed(1) ?? ''
      ],
    ];
    return '\uFEFF${rows.map((r) => r.map(escape).join(',')).join('\r\n')}\r\n';
  }
}
