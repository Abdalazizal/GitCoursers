/// Read-only daily study focus, derived from existing plan records.
class DashboardFocus {
  static DateTime _date(DateTime d) => DateTime(d.year, d.month, d.day);

  static List<Map<String, dynamic>> dueToday(List<Map<String, dynamic>> tasks,
          {DateTime? now, int limit = 5}) =>
      _filter(tasks, now: now, limit: limit, overdue: false);

  static List<Map<String, dynamic>> overdue(List<Map<String, dynamic>> tasks,
          {DateTime? now, int limit = 5}) =>
      _filter(tasks, now: now, limit: limit, overdue: true);

  static List<Map<String, dynamic>> _filter(List<Map<String, dynamic>> tasks,
      {DateTime? now, required int limit, required bool overdue}) {
    final today = _date(now ?? DateTime.now());
    final result = <Map<String, dynamic>>[];
    for (final task in tasks) {
      if (task['done'] == true) continue;
      final raw = task['date'];
      if (raw is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(raw)) {
        continue;
      }
      final parsed = DateTime.tryParse(raw);
      if (parsed == null || parsed.toIso8601String().substring(0, 10) != raw) {
        continue;
      }
      final day = _date(parsed);
      if (overdue ? day.isBefore(today) : day.isAtSameMomentAs(today)) {
        result.add(Map<String, dynamic>.from(task));
      }
    }
    result.sort((a, b) {
      final byDate = a['date'].toString().compareTo(b['date'].toString());
      return byDate != 0
          ? byDate
          : (a['title'] ?? '')
              .toString()
              .compareTo((b['title'] ?? '').toString());
    });
    return result.take(limit < 0 ? 0 : limit).toList();
  }

  static int weeklyTotal(List<int> counts) =>
      counts.fold<int>(0, (a, b) => a + b);
}
