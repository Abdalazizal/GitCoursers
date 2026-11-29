/// Read-only snapshot for the learner's home dashboard.
class HomeOverview {
  /// Accept only real calendar dates; DateTime.parse may normalize overflow days.
  static DateTime? _dateOnly(Object? value) {
    if (value is! String || !RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value)) {
      return null;
    }
    final parsed = DateTime.tryParse(value);
    if (parsed == null || parsed.toIso8601String().substring(0, 10) != value) {
      return null;
    }
    return DateTime(parsed.year, parsed.month, parsed.day);
  }

  static Map<String, int> summary({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> assessments,
    DateTime? now,
  }) {
    final date = now ?? DateTime.now();
    final today = DateTime(date.year, date.month, date.day);
    final nodeIds = nodes.map((e) => e['id']?.toString()).toSet();
    final completedIds = progress
        .where((e) => e['status'] == 2)
        .map((e) => e['id']?.toString())
        .where(nodeIds.contains)
        .toSet();
    final completedTasks = plan.where((e) => e['done'] == true).length;
    final overdue = plan.where((e) {
      if (e['done'] == true) return false;
      final due = _dateOnly(e['date']);
      return due != null && due.isBefore(today);
    }).length;
    return {
      'lessons': nodes.length,
      'lessonsDone': completedIds.length,
      'tasks': plan.length,
      'tasksDone': completedTasks,
      'overdue': overdue,
      'assessments': assessments.length,
    };
  }

  static List<Map<String, dynamic>> timeline(List<Map<String, dynamic>> plan,
      {int limit = 10}) {
    final items = plan
        .where((e) =>
            e['done'] == true &&
            DateTime.tryParse(e['completedAt']?.toString() ?? '') != null)
        .map((e) => Map<String, dynamic>.from(e))
        .toList();
    items.sort((a, b) => DateTime.parse(b['completedAt'].toString())
        .compareTo(DateTime.parse(a['completedAt'].toString())));
    return items.take(limit < 0 ? 0 : limit).toList();
  }
}
