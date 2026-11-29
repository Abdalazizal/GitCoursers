import '../calendar/academic_calendar.dart';
import 'home_hub.dart';
import '../learning/day_plan_schedule.dart';

/// Pure urgency rules for the urgent-tasks screen. Nothing here writes data.
///
/// Escalation rule (documented so the user can check it): an unfinished task
/// is escalated when an exam starts within [examWindowDays] days from today
/// and the task is due on or before that exam's day. Escalated tasks are
/// listed first, and the exam that caused it is named in the row.
class HomeUrgency {
  static const examWindowDays = 3;
  static const statuses = <String>{'all', 'overdue', 'upcoming', 'escalated'};
  static const periods = <String, int>{'all': -1, 'week': 7, 'month': 30};
  static const kinds = <String>{'all', 'manual', 'learning'};

  static const digestHour = 18;

  /// A timed task becomes overdue at its chosen minute. Date-only legacy
  /// tasks become overdue only on the following calendar day.
  static bool isOverdue(Map<String, dynamic> task, DateTime now) {
    if (task['done'] == true) return false;
    final due = HomeHub.validDate(task['date']);
    if (due == null) return false;
    final chosen = DayPlanSchedule.start(task);
    if (chosen != null) return chosen.isBefore(now);
    return DateTime(due.year, due.month, due.day)
        .isBefore(DateTime(now.year, now.month, now.day));
  }

  /// Exact deadline when chosen; null for date-only tasks (no invented hour).
  static DateTime? deadline(Map<String, dynamic> task) =>
      DayPlanSchedule.start(task);

  static int overdueCount(List<Map<String, dynamic>> tasks, DateTime now) =>
      tasks.where((task) => isOverdue(task, now)).length;

  /// Ordered overdue tasks: escalation first, then earliest chosen deadline.
  /// Date-only tasks sort by their day without implying a clock time.
  static List<Map<String, dynamic>> rankedOverdue(
      List<Map<String, dynamic>> tasks, DateTime now) {
    final result = tasks
        .where((task) => isOverdue(task, now))
        .map((task) => Map<String, dynamic>.from(task))
        .toList();
    result.sort((a, b) {
      final ae = a['escalatedBy'] != null ? 0 : 1;
      final be = b['escalatedBy'] != null ? 0 : 1;
      if (ae != be) return ae.compareTo(be);
      final ad = deadline(a) ?? HomeHub.validDate(a['date'])!;
      final bd = deadline(b) ?? HomeHub.validDate(b['date'])!;
      final order = ad.compareTo(bd);
      return order != 0
          ? order
          : (a['id']?.toString() ?? '').compareTo(b['id']?.toString() ?? '');
    });
    return result;
  }

  /// The next 18:00 local time when overdue tasks exist, otherwise null.
  static DateTime? digestTime(List<Map<String, dynamic>> tasks, DateTime now,
      {int hour = digestHour, int minute = 0}) {
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) {
      throw const FormatException('Invalid daily reminder clock time');
    }
    if (overdueCount(tasks, now) == 0) return null;
    var at = DateTime(now.year, now.month, now.day, hour, minute);
    if (!at.isAfter(now)) {
      final next = DateTime(now.year, now.month, now.day + 1, hour, minute);
      at = next;
    }
    return at;
  }

  /// Exams occurring from today up to [days] days ahead, soonest first.
  static List<Map<String, dynamic>> upcomingExams(
      List<Map<String, dynamic>> events, DateTime now,
      {int days = 7}) {
    final from = DateTime(now.year, now.month, now.day);
    final exams = AcademicCalendar.occurrences(
            events, from, from.add(Duration(days: days + 1)))
        .where((e) => e['type'] == 'exam' && e['status'] != 'done')
        .toList();
    return exams;
  }

  static DateTime? _examDay(Map<String, dynamic> exam) {
    final start = DateTime.tryParse(exam['instanceStartUtc']?.toString() ?? '');
    if (start == null) return null;
    final local = start.toLocal();
    return DateTime(local.year, local.month, local.day);
  }

  /// Returns copies of unfinished tasks, with `escalatedBy` and `daysToExam`
  /// set when the rule applies. Escalated tasks come first, then by date.
  static List<Map<String, dynamic>> escalate(List<Map<String, dynamic>> tasks,
      List<Map<String, dynamic>> exams, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    final result = <Map<String, dynamic>>[];
    for (final task in tasks) {
      if (task['done'] == true) continue;
      final due = HomeHub.validDate(task['date']);
      if (due == null) continue;
      final copy = Map<String, dynamic>.from(task);
      Map<String, dynamic>? nearest;
      int? nearestDays;
      for (final exam in exams) {
        final examDay = _examDay(exam);
        if (examDay == null) continue;
        final days = examDay.difference(today).inDays;
        if (days < 0 || days > examWindowDays) continue;
        final dueBeforeExam =
            !DateTime(due.year, due.month, due.day).isAfter(examDay);
        if (!dueBeforeExam) continue;
        if (nearestDays == null || days < nearestDays) {
          nearest = exam;
          nearestDays = days;
        }
      }
      if (nearest != null) {
        copy['escalatedBy'] = nearest['title']?.toString() ?? 'اختبار';
        copy['daysToExam'] = nearestDays;
      }
      result.add(copy);
    }
    result.sort((a, b) {
      final ea = a['escalatedBy'] != null ? 0 : 1;
      final eb = b['escalatedBy'] != null ? 0 : 1;
      if (ea != eb) return ea.compareTo(eb);
      final ad = deadline(a) ?? HomeHub.validDate(a['date'])!;
      final bd = deadline(b) ?? HomeHub.validDate(b['date'])!;
      return ad.compareTo(bd);
    });
    return result;
  }

  /// Filters rows by status and, when given, by subject. [subjects] maps a
  /// task's nodeId to its subject title; tasks without a subject match only
  /// when no subject filter is set.
  static List<Map<String, dynamic>> filter(List<Map<String, dynamic>> rows,
      {required DateTime now,
      String status = 'all',
      String? subject,
      Map<String, String?> subjects = const {},
      String period = 'all',
      String kind = 'all'}) {
    if (!statuses.contains(status)) throw ArgumentError('Unknown status');
    if (!periods.containsKey(period)) throw ArgumentError('Unknown period');
    if (!kinds.contains(kind)) throw ArgumentError('Unknown kind');
    final span = periods[period]!;
    final today = DateTime(now.year, now.month, now.day);
    return rows.where((row) {
      final due = HomeHub.validDate(row['date']);
      if (due == null) return false;
      final days =
          DateTime(due.year, due.month, due.day).difference(today).inDays;
      final statusOk = switch (status) {
        'overdue' => isOverdue(row, now),
        'upcoming' => !isOverdue(row, now) && days >= 0 && days <= 2,
        'escalated' => row['escalatedBy'] != null,
        _ => true,
      };
      if (!statusOk) return false;
      if (span >= 0 && days.abs() > span) return false;
      final isManual = (row['nodeId']?.toString() ?? '').startsWith('manual:');
      if (kind == 'manual' && !isManual) return false;
      if (kind == 'learning' && isManual) return false;
      if (subject == null) return true;
      return subjects[row['nodeId']?.toString()] == subject;
    }).toList();
  }

  /// Tasks completed on [now]'s local day, counted from their completion timestamps.
  static int doneToday(List<Map<String, dynamic>> tasks, DateTime now) {
    final today = DateTime(now.year, now.month, now.day);
    return tasks.where((t) {
      if (t['done'] != true) return false;
      final at = DateTime.tryParse(t['completedAt']?.toString() ?? '');
      if (at == null) return false;
      final local = at.toLocal();
      return DateTime(local.year, local.month, local.day) == today;
    }).length;
  }
}
