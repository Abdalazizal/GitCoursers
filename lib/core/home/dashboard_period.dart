/// Recorded completions only. All calculations are read-only and can be tested
/// without Flutter, clock mocks or a device.
enum DashboardPeriodMode { week, month, custom }

class DashboardPeriod {
  const DashboardPeriod({required this.start, required this.end});

  /// Inclusive local midnight.
  final DateTime start;

  /// Exclusive local midnight (first day after the period).
  final DateTime end;

  static DateTime _date(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  factory DashboardPeriod.week(DateTime now, {int offset = 0}) {
    final today = _date(now);
    final monday = DateTime(
        today.year, today.month, today.day - now.weekday + 1 - 7 * offset);
    return DashboardPeriod(
        start: monday, end: monday.add(const Duration(days: 7)));
  }

  factory DashboardPeriod.month(DateTime now, {int offset = 0}) {
    final first = DateTime(now.year, now.month - offset, 1);
    return DashboardPeriod(
        start: first, end: DateTime(first.year, first.month + 1, 1));
  }

  factory DashboardPeriod.custom(DateTime start, DateTime inclusiveEnd) {
    final first = _date(start), last = _date(inclusiveEnd);
    if (last.isBefore(first) || last.difference(first).inDays > 365) {
      throw const FormatException('الفترة يجب أن تتراوح بين يوم و366 يوماً');
    }
    return DashboardPeriod(
        start: first, end: DateTime(last.year, last.month, last.day + 1));
  }

  int get dayCount => DateTime.utc(end.year, end.month, end.day)
      .difference(DateTime.utc(start.year, start.month, start.day))
      .inDays;
  DashboardPeriod get previous => DashboardPeriod(
      start: DateTime(start.year, start.month, start.day - dayCount),
      end: start);

  bool contains(DateTime value) =>
      !value.isBefore(start) && value.isBefore(end);
  static DateTime? completionTime(Map<String, dynamic> row) {
    if (row['done'] != true) return null;
    final stamp = DateTime.tryParse(row['completedAt']?.toString() ?? '');
    return stamp?.toLocal();
  }

  List<Map<String, dynamic>> completed(List<Map<String, dynamic>> plan) => [
        for (final row in plan)
          if (completionTime(row) != null && contains(completionTime(row)!))
            row,
      ];

  int count(List<Map<String, dynamic>> plan) => completed(plan).length;

  /// Returns daily counts on short windows, or seven-day buckets on long
  /// windows. Never converts a task's planned date into a completion.
  List<DashboardPeriodBucket> buckets(List<Map<String, dynamic>> plan) {
    final span = dayCount <= 14 ? 1 : 7;
    final result = <DashboardPeriodBucket>[];
    final rows = completed(plan);
    for (var index = 0; index < dayCount; index += span) {
      final from = DateTime(start.year, start.month, start.day + index);
      final to = DateTime(start.year, start.month,
          start.day + (index + span < dayCount ? index + span : dayCount));
      result.add(DashboardPeriodBucket(
          start: from,
          end: to,
          count: rows.where((row) {
            final at = completionTime(row)!;
            return !at.isBefore(from) && at.isBefore(to);
          }).length));
    }
    return result;
  }
}

class DashboardPeriodBucket {
  const DashboardPeriodBucket(
      {required this.start, required this.end, required this.count});
  final DateTime start, end;
  final int count;
}

/// Countable learning achievements from the existing RecentActivity source.
/// Started-but-unfinished lessons are excluded from completion charts.
class DashboardPeriodEvents {
  static DateTime? eventTime(Map<String, String> event) =>
      DateTime.tryParse(event['at'] ?? '')?.toLocal();

  static bool isAchievement(Map<String, String> event) =>
      event['kind'] == 'task' ||
      event['kind'] == 'assessment' ||
      (event['kind'] == 'lesson' && event['detail'] == 'مكتمل');

  static List<Map<String, String>> inWindow(
          List<Map<String, String>> events, DashboardPeriod window,
          {String kind = 'all'}) =>
      [
        for (final event in events)
          if (isAchievement(event) &&
              (kind == 'all' || event['kind'] == kind) &&
              eventTime(event) != null &&
              window.contains(eventTime(event)!))
            event,
      ];

  static List<DashboardPeriodBucket> buckets(
      List<Map<String, String>> events, DashboardPeriod window,
      {String kind = 'all'}) {
    final selected = inWindow(events, window, kind: kind);
    final span = window.dayCount <= 14 ? 1 : 7;
    final result = <DashboardPeriodBucket>[];
    for (var i = 0; i < window.dayCount; i += span) {
      final from =
          DateTime(window.start.year, window.start.month, window.start.day + i);
      final to = DateTime(
          window.start.year,
          window.start.month,
          window.start.day +
              (i + span < window.dayCount ? i + span : window.dayCount));
      final count = selected.where((e) {
        final at = eventTime(e)!;
        return !at.isBefore(from) && at.isBefore(to);
      }).length;
      result.add(DashboardPeriodBucket(start: from, end: to, count: count));
    }
    return result;
  }
}
