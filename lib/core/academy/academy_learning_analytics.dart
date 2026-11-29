import '../learning/lesson_progress.dart';

/// Read-only learning evidence attributed by the real curriculum parent chain.
/// This is local, self-reported progress, NOT independently verified learning.
class AcademyLearningAnalytics {
  static List<Map<String, dynamic>> fieldRows(List<Map<String, dynamic>> nodes,
          List<Map<String, dynamic>> progress) =>
      _rows(nodes, progress, 'field');

  static List<Map<String, dynamic>> specializationRows(
          List<Map<String, dynamic>> nodes,
          List<Map<String, dynamic>> progress) =>
      _rows(nodes, progress, 'discipline');

  static List<Map<String, dynamic>> _rows(List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> progress, String type) {
    final issues = LessonProgress.validate(progress);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    final byId = <String, Map<String, dynamic>>{
      for (final n in nodes)
        if (n['id'] is String) n['id'] as String: n,
    };
    final progressById = <String, Map<String, dynamic>>{
      for (final p in progress) p['id'] as String: p,
    };
    final result = <String, Map<String, dynamic>>{
      for (final n
          in nodes.where((n) => n['type'] == type && n['archived'] != true))
        if (n['id'] is String)
          n['id'] as String: {
            'id': n['id'],
            'title': n['title'],
            'lessons': 0,
            'started': 0,
            'completed': 0,
            'completionEvents': 0,
            'activityEvents': 0,
            'legacyCompletions': 0,
            'latestActivityAt': null,
          },
    };
    for (final lesson
        in nodes.where((n) => n['type'] == 'lesson' && n['archived'] != true)) {
      final id = lesson['id'];
      if (id is! String) continue;
      final ancestors = <String>{};
      var current = lesson;
      String? rootId;
      var broken = false;
      while (current['parentId'] is String &&
          (current['parentId'] as String).isNotEmpty) {
        final parentId = current['parentId'] as String;
        if (!ancestors.add(parentId)) {
          broken = true;
          break;
        }
        final parent = byId[parentId];
        if (parent == null || parent['archived'] == true) {
          broken = true;
          break;
        }
        if (parent['type'] == type) rootId = parentId;
        current = parent;
      }
      if (broken || rootId == null || !result.containsKey(rootId)) continue;
      final row = result[rootId]!;
      row['lessons'] = (row['lessons'] as int) + 1;
      final state = progressById[id];
      if (state == null) continue;
      if (state['status'] == 1) row['started'] = (row['started'] as int) + 1;
      if (state['status'] == 2) {
        row['completed'] = (row['completed'] as int) + 1;
      }
      final events = state['transitions'];
      var completedFromEvent = false;
      if (events is List) {
        for (final event in events) {
          if (event is! Map || event['at'] is! String) continue;
          final time = DateTime.tryParse(event['at'] as String);
          if (time == null) continue;
          row['activityEvents'] = (row['activityEvents'] as int) + 1;
          final oldLatest = row['latestActivityAt'] as String?;
          if (oldLatest == null || time.isAfter(DateTime.parse(oldLatest))) {
            row['latestActivityAt'] = time.toUtc().toIso8601String();
          }
          if (event['to'] == 2) {
            row['completionEvents'] = (row['completionEvents'] as int) + 1;
            completedFromEvent = true;
          }
        }
      }
      if (state['status'] == 2 && !completedFromEvent) {
        row['legacyCompletions'] = (row['legacyCompletions'] as int) + 1;
      }
    }
    return result.values.toList();
  }
}
