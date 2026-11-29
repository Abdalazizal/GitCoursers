import 'performance_indicators.dart';

/// Auditable learning-quality and study-adherence signals from locally stored data.
/// They are descriptive; self-reported scores are not proof of mastery.
class PerformanceQuality {
  static DateTime? _date(Object? value) =>
      DateTime.tryParse(value?.toString() ?? '')?.toLocal();
  static bool _in(Object? value, DateTime start, DateTime end) {
    final at = _date(value);
    return at != null && !at.isBefore(start) && !at.isAfter(end);
  }

  static Map<String, int?> summarize({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required DateTime start,
    required DateTime end,
  }) {
    if (!end.isAfter(start)) throw ArgumentError('Invalid time window');
    final inWindow =
        assessments.where((a) => _in(a['completedAt'], start, end)).toList();
    final objective = inWindow
        .where((a) =>
            a['grading'] == 'objective_auto' &&
            a['percent'] is num &&
            (a['percent'] as num) >= 0 &&
            (a['percent'] as num) <= 100)
        .toList();
    final self = inWindow
        .where((a) =>
            a['grading'] != 'objective_auto' &&
            a['percent'] is num &&
            (a['percent'] as num) >= 0 &&
            (a['percent'] as num) <= 100)
        .toList();
    int? mean(List<Map<String, dynamic>> rows) => rows.isEmpty
        ? null
        : (rows.fold<double>(
                    0, (sum, a) => sum + (a['percent'] as num).toDouble()) /
                rows.length)
            .round();
    final doneLessons = progress
        .where((p) => p['status'] == 2 && _in(p['completedAt'], start, end))
        .length;
    // Scheduled tasks are day-granularity only: the date is not an exact timestamp.
    final startDay = DateTime(start.year, start.month, start.day);
    final endDay = DateTime(end.year, end.month, end.day);
    final scheduled = plan.where((t) {
      final date = _date(t['date']);
      if (date == null) return false;
      final day = DateTime(date.year, date.month, date.day);
      return !day.isBefore(startDay) && !day.isAfter(endDay);
    }).toList();
    final completedScheduled = scheduled.where((t) => t['done'] == true).length;
    final onTime = scheduled.where((t) {
      if (t['done'] != true) return false;
      final completed = _date(t['completedAt']);
      final due = _date(t['date']);
      if (completed == null || due == null) return false;
      // Due date has no time: on-time means completed by the end of due day.
      return !DateTime(completed.year, completed.month, completed.day)
          .isAfter(DateTime(due.year, due.month, due.day));
    }).length;
    final overdueOpen = scheduled.where((t) {
      final due = _date(t['date']);
      return t['done'] != true &&
          due != null &&
          DateTime(due.year, due.month, due.day)
              .isBefore(DateTime(end.year, end.month, end.day));
    }).length;
    final completedWithoutTimestamp = scheduled
        .where((t) => t['done'] == true && _date(t['completedAt']) == null)
        .length;
    return {
      'objectiveAttempts': objective.length,
      'objectiveAverage': mean(objective),
      'selfAssessments': self.length,
      'selfAverage': mean(self),
      'lessonsCompleted': doneLessons,
      'scheduledTasks': scheduled.length,
      'scheduledCompleted': completedScheduled,
      'completionRate': scheduled.isEmpty
          ? null
          : (100 * completedScheduled / scheduled.length).round(),
      'onTimeTasks': onTime,
      'onTimeRate': completedScheduled == 0
          ? null
          : (100 * onTime / completedScheduled).round(),
      'overdueOpen': overdueOpen,
      'completedMissingTime': completedWithoutTimestamp,
    };
  }

  /// One consistent filter pipeline for all screen metrics and exported reports.
  static Map<String, List<Map<String, dynamic>>> filter({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> assessments,
    required List<Map<String, dynamic>> nodes,
    required String subject,
    required String track,
    required String priority,
    required String status,
    required String source,
  }) {
    final filteredPlan = PerformanceIndicators.filterTasks(plan,
        priority: priority, status: status);
    final filteredAssessments = assessments.where((a) {
      if (source == 'objective') return a['grading'] == 'objective_auto';
      if (source == 'self') return a['grading'] != 'objective_auto';
      return true;
    }).toList();
    return PerformanceIndicators.scoped(
        plan: filteredPlan,
        progress: progress,
        assessments: filteredAssessments,
        nodes: nodes,
        subject: subject,
        track: track);
  }
}
