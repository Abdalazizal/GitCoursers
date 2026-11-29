/// Read-only dashboard activity computed from local study plan records.
class DashboardActivity {
  static DateTime _day(DateTime value) =>
      DateTime(value.year, value.month, value.day);

  static DateTime? _dateOnly(Object? value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null || parsed.toIso8601String().substring(0, 10) != value) {
      return null;
    }
    return _day(parsed);
  }

  /// Completion counts use recorded completion timestamps, not scheduled dates.
  static List<int> completionsThisWeek(List<Map<String, dynamic>> plan,
      {DateTime? now}) {
    final today = _day(now ?? DateTime.now());
    final monday = today.subtract(Duration(days: today.weekday - 1));
    final counts = List<int>.filled(7, 0);
    for (final row in plan) {
      if (row['done'] != true) continue;
      final completed = DateTime.tryParse(row['completedAt']?.toString() ?? '');
      if (completed == null) continue;
      final index = _day(completed).difference(monday).inDays;
      if (index >= 0 && index < 7 && !_day(completed).isAfter(today)) {
        counts[index]++;
      }
    }
    return counts;
  }

  /// Total recorded completions in the Monday-to-Sunday week that is
  /// [weeksAgo] weeks before the week containing [now]. Future days are excluded.
  static int completionsInWeek(List<Map<String, dynamic>> plan,
      {DateTime? now, int weeksAgo = 0}) {
    final today = _day(now ?? DateTime.now());
    final monday =
        today.subtract(Duration(days: today.weekday - 1 + 7 * weeksAgo));
    var total = 0;
    for (final row in plan) {
      if (row['done'] != true) continue;
      final completed = DateTime.tryParse(row['completedAt']?.toString() ?? '');
      if (completed == null) continue;
      final day = _day(completed);
      final index = day.difference(monday).inDays;
      if (index >= 0 && index < 7 && !day.isAfter(today)) total++;
    }
    return total;
  }

  /// Upcoming uncompleted tasks, ordered by scheduled date (today included).
  static List<Map<String, dynamic>> upcoming(List<Map<String, dynamic>> plan,
      {DateTime? now, int limit = 5}) {
    final today = _day(now ?? DateTime.now());
    final tasks = plan
        .where((row) {
          if (row['done'] == true) return false;
          final date = _dateOnly(row['date']);
          return date != null && !date.isBefore(today);
        })
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    tasks.sort((a, b) => a['date'].toString().compareTo(b['date'].toString()));
    return tasks.take(limit < 0 ? 0 : limit).toList();
  }

  /// Consecutive days, ending today (or yesterday if today has no completion),
  /// that have at least one recorded completion timestamp.
  static int streakDays(List<Map<String, dynamic>> plan, {DateTime? now}) {
    final days = <DateTime>{};
    for (final row in plan) {
      if (row['done'] != true) continue;
      final completed = DateTime.tryParse(row['completedAt']?.toString() ?? '');
      if (completed != null) days.add(_day(completed));
    }
    var cursor = _day(now ?? DateTime.now());
    if (!days.contains(cursor)) {
      cursor = cursor.subtract(const Duration(days: 1));
    }
    var count = 0;
    while (days.contains(cursor)) {
      count++;
      cursor = cursor.subtract(const Duration(days: 1));
    }
    return count;
  }

  static double ratio(int done, int total) =>
      total <= 0 ? 0 : (done / total).clamp(0.0, 1.0).toDouble();
}
