/// Period-scoped, self-reported assessment analytics. No automatic grading.
class PerformanceTrends {
  static List<Map<String, dynamic>> within(
      List<Map<String, dynamic>> history, DateTime from, DateTime until) {
    final rows = <Map<String, dynamic>>[];
    for (final row in history) {
      final date = DateTime.tryParse(row['completedAt']?.toString() ?? '');
      if (date == null || date.isBefore(from) || date.isAfter(until)) continue;
      if (row['percent'] is! num) continue;
      rows.add(row);
    }
    rows.sort((a, b) =>
        (a['completedAt'] as String).compareTo(b['completedAt'] as String));
    return rows;
  }

  static double? average(List<Map<String, dynamic>> rows) {
    final values = rows
        .where((r) => r['percent'] is num)
        .map((r) => (r['percent'] as num).toDouble())
        .toList();
    if (values.isEmpty) return null;
    return values.reduce((a, b) => a + b) / values.length;
  }

  /// Aggregates correct/total rather than averaging rounded percentages.
  static Map<String, double> subjects(List<Map<String, dynamic>> rows) {
    final totals = <String, List<int>>{};
    for (final row in rows) {
      final raw = row['bySubject'];
      if (raw is! Map) continue;
      for (final entry in raw.entries) {
        if (entry.value is! Map) continue;
        final stat = entry.value as Map;
        final total = stat['total'];
        final correct = stat['correct'];
        if (total is! int ||
            correct is! int ||
            total <= 0 ||
            correct < 0 ||
            correct > total) {
          continue;
        }
        final pair = totals.putIfAbsent(entry.key.toString(), () => [0, 0]);
        pair[0] += correct;
        pair[1] += total;
      }
    }
    return {
      for (final entry in totals.entries)
        entry.key: 100 * entry.value[0] / entry.value[1]
    };
  }

  static List<Map<String, dynamic>> buckets(
      List<Map<String, dynamic>> history, DateTime now,
      {required bool monthly, int count = 6}) {
    final result = <Map<String, dynamic>>[];
    for (var i = count - 1; i >= 0; i--) {
      final DateTime from;
      final DateTime until;
      if (monthly) {
        from = DateTime(now.year, now.month - i, 1);
        until = DateTime(now.year, now.month - i + 1, 1)
            .subtract(const Duration(microseconds: 1));
      } else {
        final today = DateTime(now.year, now.month, now.day);
        from = today.subtract(Duration(days: i * 7 + 6));
        until = today
            .subtract(Duration(days: i * 7))
            .add(const Duration(days: 1))
            .subtract(const Duration(microseconds: 1));
      }
      final rows = within(history, from, until);
      result.add({
        'from': from,
        'until': until,
        'count': rows.length,
        'average': average(rows)
      });
    }
    return result;
  }
}
