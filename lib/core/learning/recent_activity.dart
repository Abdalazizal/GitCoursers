/// Recent learning activity built only from records that carry a real
/// timestamp. Each entry names the stored source it came from, so the screen
/// can show where every row was read.
class RecentActivity {
  static DateTime? _time(Object? value) {
    if (value is! String || value.isEmpty) return null;
    return DateTime.tryParse(value);
  }

  static List<Map<String, String>> build({
    required List<Map<String, dynamic>> plan,
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> assessments,
    int limit = 10,
  }) {
    final titles = {
      for (final n in nodes) n['id']?.toString(): n['title']?.toString()
    };
    final events = <({DateTime at, Map<String, String> row})>[];

    for (final task in plan) {
      final at = _time(task['completedAt']);
      if (task['done'] != true || at == null) continue;
      events.add((
        at: at,
        row: {
          'kind': 'task',
          'title': task['title']?.toString() ?? 'مهمة دراسية',
          'detail': 'مهمة منجزة',
          'source': 'خطة الدراسة',
          'at': at.toIso8601String(),
        }
      ));
    }

    for (final item in progress) {
      final status = item['status'];
      final at =
          status == 2 ? _time(item['completedAt']) : _time(item['updatedAt']);
      if (at == null || (status != 1 && status != 2)) continue;
      final title = titles[item['id']?.toString()];
      events.add((
        at: at,
        row: {
          'kind': 'lesson',
          'title': (title == null || title.isEmpty) ? 'عنصر دراسي' : title,
          'detail': status == 2 ? 'مكتمل' : 'قيد الدراسة',
          'source': 'سجل التقدم',
          'subjects': subjectFor(item['id']?.toString() ?? '', nodes) ?? '',
          'at': at.toIso8601String(),
        }
      ));
    }

    for (final item in assessments) {
      final at = _time(item['completedAt']);
      if (at == null) continue;
      final total = item['total'];
      final correct = item['correct'];
      final percent = item['percent'];
      events.add((
        at: at,
        row: {
          'kind': 'assessment',
          'title': 'تقييم ذاتي',
          'detail': (total is int && correct is int && percent is int)
              ? '$percent% ($correct من $total)'
              : 'تقييم محفوظ',
          'source': 'سجل التقييمات',
          'subjects': _subjectsOf(item),
          'at': at.toIso8601String(),
        }
      ));
    }

    events.sort((a, b) => b.at.compareTo(a.at));
    return events.take(limit < 0 ? 0 : limit).map((e) => e.row).toList();
  }

  /// Lessons whose latest recorded state is "قيد الدراسة", newest update first.
  /// Only the latest state per lesson is stored, so no position inside a lesson is shown.
  static List<Map<String, String>> inProgressLessons({
    required List<Map<String, dynamic>> progress,
    required List<Map<String, dynamic>> nodes,
    int limit = 5,
  }) {
    final titles = {
      for (final n in nodes) n['id']?.toString(): n['title']?.toString()
    };
    final rows = <({DateTime at, Map<String, String> row})>[];
    for (final item in progress) {
      if (item['status'] != 1) continue;
      final at = _time(item['updatedAt']);
      if (at == null) continue;
      final title = titles[item['id']?.toString()];
      rows.add((
        at: at,
        row: {
          'title': (title == null || title.isEmpty) ? 'عنصر دراسي' : title,
          'updatedAt': at.toIso8601String(),
        }
      ));
    }
    rows.sort((a, b) => b.at.compareTo(a.at));
    return rows.take(limit < 0 ? 0 : limit).map((e) => e.row).toList();
  }

  /// Keeps rows of one kind ('task', 'lesson', 'assessment'); 'all' keeps every row.
  static List<Map<String, String>> filter(
          List<Map<String, String>> rows, String kind) =>
      kind == 'all'
          ? List.of(rows)
          : rows.where((row) => row['kind'] == kind).toList();

  /// Keeps rows whose recorded time falls in a period: 'today', 'week' (last 7 days,
  /// including today) or 'all'. Rows without a readable time are dropped for a period filter.
  static List<Map<String, String>> inPeriod(
      List<Map<String, String>> rows, String period, DateTime now) {
    if (period == 'all') return List.of(rows);
    final today = DateTime(now.year, now.month, now.day);
    final start =
        period == 'today' ? today : today.subtract(const Duration(days: 6));
    return rows.where((row) {
      final at = DateTime.tryParse(row['at'] ?? '');
      return at != null && !at.isBefore(start);
    }).toList();
  }

  /// Subject of a lesson: its nearest ancestor (or itself) at level 1, which is
  /// the 'تخصص' level of the learning graph. Returns null when no such ancestor exists.
  static String? subjectFor(String id, List<Map<String, dynamic>> nodes) =>
      ancestorAtLevel(id, nodes, 1);

  /// Title of the nearest ancestor (or the node itself) at [level] of the learning graph, or null.
  static String? ancestorAtLevel(
      String id, List<Map<String, dynamic>> nodes, int level) {
    final byId = {for (final n in nodes) n['id']?.toString() ?? '': n};
    var cursor = id;
    final seen = <String>{};
    while (cursor.isNotEmpty && byId.containsKey(cursor) && seen.add(cursor)) {
      final node = byId[cursor]!;
      if (node['level'] == level) {
        final title = node['title']?.toString().trim() ?? '';
        return title.isEmpty ? null : title;
      }
      cursor = node['parentId']?.toString() ?? '';
    }
    return null;
  }

  /// Subjects recorded on an assessment, from its per-subject breakdown keys.
  static String _subjectsOf(Map<String, dynamic> item) {
    final raw = item['bySubject'];
    if (raw is! Map) return '';
    final names = raw.keys
        .map((k) => k.toString().trim())
        .where((k) => k.isNotEmpty)
        .toList()
      ..sort();
    return names.join('|');
  }

  /// Distinct subjects across rows, sorted.
  static List<String> subjectsIn(List<Map<String, String>> rows) {
    final names = <String>{};
    for (final row in rows) {
      names.addAll(
          (row['subjects'] ?? '').split('|').where((n) => n.isNotEmpty));
    }
    return names.toList()..sort();
  }

  /// Keeps rows linked to [subject]; 'all' keeps every row. Tasks carry no subject, so they drop out.
  static List<Map<String, String>> inSubject(
      List<Map<String, String>> rows, String subject) {
    if (subject == 'all') return List.of(rows);
    return rows
        .where((row) => (row['subjects'] ?? '').split('|').contains(subject))
        .toList();
  }
}
