import 'study_duration.dart';

/// Optional, user-chosen local wall-clock appointment for a study task.
/// Existing date-only tasks remain valid and are never assigned an invented hour.
class DayPlanSchedule {
  static DateTime? start(Map<String, dynamic> row) {
    final raw = row['startAt'];
    if (raw == null) return null;
    if (raw is! String ||
        !RegExp(r'^\d{4}-\d{2}-\d{2}T\d{2}:\d{2}:00$').hasMatch(raw)) {
      return null;
    }
    final parsed = DateTime.tryParse(raw);
    if (parsed == null ||
        parsed.isUtc ||
        parsed.toIso8601String().substring(0, 19) != raw) {
      return null;
    }
    if (row['date'] != raw.substring(0, 10)) return null;
    return parsed;
  }

  static String encode(DateTime date) =>
      DateTime(date.year, date.month, date.day, date.hour, date.minute)
          .toIso8601String()
          .substring(0, 19);

  static List<String> conflicts(List<Map<String, dynamic>> tasks) {
    final timed = <({String id, DateTime start, DateTime end})>[];
    for (final task in tasks) {
      if (task['done'] == true) continue;
      final value = start(task);
      if (value == null) continue;
      timed.add((
        id: task['id']?.toString() ?? '',
        start: value,
        end: value.add(Duration(seconds: StudyDuration.seconds(task)))
      ));
    }
    timed.sort((a, b) => a.start.compareTo(b.start));
    final issues = <String>[];
    for (var i = 0; i < timed.length; i++) {
      for (var j = i + 1;
          j < timed.length && timed[j].start.isBefore(timed[i].end);
          j++) {
        if (timed[j].end.isAfter(timed[i].start)) {
          issues.add('${timed[i].id} ↔ ${timed[j].id}');
        }
      }
    }
    return issues;
  }

  /// Ordered appointments for a chosen local calendar day. Untimed tasks are
  /// intentionally excluded; no hour is invented for legacy tasks.
  static List<Map<String, dynamic>> agenda(
      List<Map<String, dynamic>> tasks, DateTime day) {
    final result = tasks
        .where((row) {
          final value = start(row);
          return value != null &&
              value.year == day.year &&
              value.month == day.month &&
              value.day == day.day;
        })
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    result.sort((a, b) => start(a)!.compareTo(start(b)!));
    return result;
  }

  /// Detailed conflicts with stable IDs, including tasks that span midnight.
  /// Completed tasks do not block the schedule.
  static List<Map<String, dynamic>> conflictDetails(
      List<Map<String, dynamic>> tasks) {
    final intervals = <({String id, DateTime start, DateTime end})>[];
    for (final row in tasks) {
      if (row['done'] == true) continue;
      final at = start(row);
      final id = row['id']?.toString() ?? '';
      if (at == null || id.isEmpty) continue;
      final seconds = StudyDuration.seconds(row);
      if (seconds <= 0 || seconds > 28800) continue;
      intervals
          .add((id: id, start: at, end: at.add(Duration(seconds: seconds))));
    }
    intervals.sort((a, b) => a.start.compareTo(b.start));
    final result = <Map<String, dynamic>>[];
    for (var i = 0; i < intervals.length; i++) {
      for (var j = i + 1;
          j < intervals.length && intervals[j].start.isBefore(intervals[i].end);
          j++) {
        final a = intervals[i], b = intervals[j];
        final overlapEnd = a.end.isBefore(b.end) ? a.end : b.end;
        final seconds = overlapEnd.difference(b.start).inSeconds;
        if (seconds > 0) {
          result.add({
            'firstId': a.id,
            'secondId': b.id,
            'overlapSeconds': seconds,
            'startsAt': b.start.toIso8601String(),
          });
        }
      }
    }
    return result;
  }

  /// Day totals use exact seconds; a completed task contributes to completion
  /// regardless of whether it has a clock appointment.
  static Map<String, int> dayMetrics(
      List<Map<String, dynamic>> tasks, DateTime day) {
    final date = '${day.year.toString().padLeft(4, '0')}-'
        '${day.month.toString().padLeft(2, '0')}-'
        '${day.day.toString().padLeft(2, '0')}';
    final rows = tasks.where((r) => r['date'] == date).toList();
    final done = rows.where((r) => r['done'] == true).toList();
    return {
      'total': rows.length,
      'done': done.length,
      'pending': rows.length - done.length,
      'scheduled': rows.where((r) => start(r) != null).length,
      'plannedSeconds':
          rows.fold<int>(0, (sum, r) => sum + StudyDuration.seconds(r)),
      'completedSeconds':
          done.fold<int>(0, (sum, r) => sum + StudyDuration.seconds(r)),
    };
  }
}
