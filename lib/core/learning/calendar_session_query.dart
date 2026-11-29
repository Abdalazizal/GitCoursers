/// Pure, deterministic filtering for the study calendar. Never mutates storage.
class CalendarSessionQuery {
  static List<Map<String, dynamic>> apply(
    List<Map<String, dynamic>> source, {
    String search = '',
    String status = 'all',
    String priority = 'all',
    String order = 'date',
  }) {
    final term = search.trim().toLowerCase();
    final result = source
        .where((row) {
          if (status == 'done' && row['done'] != true) return false;
          if (status == 'pending' &&
              (row['done'] == true || row['cancelled'] == true)) {
            return false;
          }
          if (status == 'cancelled' && row['cancelled'] != true) return false;
          if (priority != 'all' && row['priority'] != priority) return false;
          if (term.isNotEmpty &&
              ![row['title'], row['subject'], row['notes']].any((value) =>
                  (value?.toString() ?? '').toLowerCase().contains(term))) {
            return false;
          }
          return true;
        })
        .map((row) => Map<String, dynamic>.from(row))
        .toList();
    const ranks = {'urgent': 0, 'high': 1, 'normal': 2, 'low': 3};
    result.sort((a, b) {
      if (order == 'priority') {
        final diff =
            (ranks[a['priority']] ?? 2).compareTo(ranks[b['priority']] ?? 2);
        if (diff != 0) return diff;
      }
      if (order == 'title') {
        final diff = (a['title']?.toString() ?? '')
            .compareTo(b['title']?.toString() ?? '');
        if (diff != 0) return diff;
      }
      return (a['startsAt']?.toString() ?? '')
          .compareTo(b['startsAt']?.toString() ?? '');
    });
    return result;
  }
}
