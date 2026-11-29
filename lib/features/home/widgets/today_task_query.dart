/// Pure task querying: no storage writes and no mutations to source records.
class TodayTaskQuery {
  static const priorities = <String, int>{
    'urgent': 0,
    'high': 1,
    'normal': 2,
    'low': 3
  };

  static List<Map<String, dynamic>> apply(
    List<Map<String, dynamic>> source, {
    String search = '',
    String status = 'all',
    String priority = 'all',
    String order = 'priority',
    String timeScope = 'all',
    DateTime? referenceDate,
  }) {
    final term = search.trim().toLowerCase();
    final today = referenceDate ?? DateTime.now();
    final midnight = DateTime(today.year, today.month, today.day);
    DateTime? taskDay(Map<String, dynamic> row) {
      final parsed = DateTime.tryParse('${row['date'] ?? ''}');
      return parsed == null
          ? null
          : DateTime(parsed.year, parsed.month, parsed.day);
    }

    final result = source.where((row) {
      final done = row['done'] == true;
      if (status == 'done' && !done) return false;
      if (status == 'pending' && done) return false;
      if (priority != 'all' && (row['priority'] ?? 'normal') != priority) {
        return false;
      }
      final date = taskDay(row);
      if (timeScope == 'overdue' &&
          (done || date == null || !date.isBefore(midnight))) {
        return false;
      }
      if (timeScope == 'today' && date != midnight) return false;
      if (timeScope == 'upcoming' &&
          (done || date == null || !date.isAfter(midnight))) {
        return false;
      }
      if (term.isEmpty) return true;
      return '${row['title'] ?? ''} ${row['notes'] ?? ''} ${row['nodeId'] ?? ''}'
          .toLowerCase()
          .contains(term);
    }).toList();
    int priorityOf(Map<String, dynamic> row) =>
        priorities[row['priority']] ?? 2;
    result.sort((a, b) {
      int comparison;
      switch (order) {
        case 'date':
          comparison = (taskDay(a) ?? DateTime(9999))
              .compareTo(taskDay(b) ?? DateTime(9999));
          break;
        case 'status':
          comparison =
              (a['done'] == true ? 1 : 0).compareTo(b['done'] == true ? 1 : 0);
          break;
        case 'title':
          comparison = '${a['title'] ?? ''}'.compareTo('${b['title'] ?? ''}');
          break;
        case 'duration':
          int duration(Map<String, dynamic> r) => r['durationSeconds'] is int
              ? r['durationSeconds'] as int
              : ((r['minutes'] as int?) ?? 0) * 60;
          comparison = duration(b).compareTo(duration(a));
          break;
        default:
          comparison = priorityOf(a).compareTo(priorityOf(b));
      }
      return comparison != 0
          ? comparison
          : '${a['id'] ?? ''}'.compareTo('${b['id'] ?? ''}');
    });
    return result;
  }
}
