import 'learning_graph.dart';

/// Read-only analytics: never alters curriculum or progress records.
class PathInsights {
  static Map<String, int> summary(List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> progress, String rootId) {
    final descendants = LearningGraph.descendants(nodes, rootId);
    final states = {for (final r in progress) r['id']?.toString(): r['status']};
    var completed = 0;
    var active = 0;
    for (final node in descendants) {
      final status = states[node['id']?.toString()];
      if (status == 2) completed++;
      if (status == 1) active++;
    }
    return {
      'total': descendants.length,
      'completed': completed,
      'active': active,
      'remaining': descendants.length - completed - active
    };
  }

  static List<Map<String, dynamic>> priorities(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress,
      {String? rootId, int limit = 8}) {
    if (limit < 0) throw ArgumentError.value(limit, 'limit');
    final selected =
        rootId == null ? nodes : LearningGraph.descendants(nodes, rootId);
    final states = {for (final r in progress) r['id']?.toString(): r['status']};
    final result = selected
        .where((n) => n['level'] == 5 || n['level'] == 6 || n['level'] == 7)
        .where((n) => states[n['id']?.toString()] != 2)
        .toList();
    // Prefer lessons already in progress, then unfinished lessons, then activities and assessments.
    result.sort((a, b) {
      int rank(Map<String, dynamic> n) =>
          (states[n['id']?.toString()] == 1 ? 0 : 10) + (n['level'] as int);
      final compare = rank(a).compareTo(rank(b));
      return compare != 0
          ? compare
          : a['title'].toString().compareTo(b['title'].toString());
    });
    return result.take(limit).toList();
  }

  static List<Map<String, dynamic>> pathCards(
      List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> progress) {
    final roots =
        nodes.where((n) => n['level'] == 2 || n['level'] == 3).toList();
    return roots
        .map((n) => <String, dynamic>{
              'id': n['id'],
              'title': n['title'],
              'level': n['level'],
              ...summary(nodes, progress, n['id'].toString()),
            })
        .toList();
  }
}
