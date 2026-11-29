import 'academy_curriculum.dart';

/// Tree operations for the sub-sections: moving an item under another parent,
/// refusing cycles, breadcrumb paths, and free cross-classification tags.
/// Pure functions; the caller commits the result through the checked path.
class AcademyTree {
  static const maxTags = 10;
  static const maxTagLength = 40;

  /// Trimmed, de-duplicated tags of at most 40 characters; at most 10 kept.
  static List<String> cleanTags(Object? raw) {
    if (raw is! List) return [];
    final out = <String>[];
    for (final value in raw) {
      if (value is! String) continue;
      final text = value.trim();
      if (text.isEmpty || text.length > maxTagLength || out.contains(text)) {
        continue;
      }
      out.add(text);
      if (out.length == maxTags) break;
    }
    return out;
  }

  /// Titles from the root down to [id], using a map built once by the caller.
  static List<String> pathTitles(
      String id, Map<String, Map<String, dynamic>> byId) {
    final titles = <String>[];
    final seen = <String>{};
    var current = byId[id];
    while (current != null && seen.add(current['id'].toString())) {
      titles.insert(0, current['title']?.toString() ?? '');
      final parent = current['parentId'];
      current = parent == null ? null : byId[parent.toString()];
    }
    return titles;
  }

  /// True when making [newParentId] the parent of [nodeId] would put the node above itself.
  static bool wouldCycle(String nodeId, String? newParentId,
      Map<String, Map<String, dynamic>> byId) {
    final seen = <String>{};
    var current = newParentId;
    while (current != null) {
      if (current == nodeId) return true;
      if (!seen.add(current)) return false;
      current = byId[current]?['parentId']?.toString();
    }
    return false;
  }

  /// Moves one draft or approved item under a new parent. Published and archived items are refused.
  static ({List<Map<String, dynamic>> nodes, List<Map<String, dynamic>> links})
      move({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    required String nodeId,
    required String? newParentId,
    DateTime? now,
  }) {
    final byId = {for (final n in nodes) n['id'].toString(): n};
    final node = byId[nodeId];
    if (node == null) throw const FormatException('عنصر غير موجود');
    if (node['archived'] == true) {
      throw const FormatException('لا يُنقل عنصر مؤرشف');
    }
    if (node['status'] == 'published') {
      throw const FormatException('اسحب العنصر المنشور إلى المراجعة أولاً');
    }
    if (newParentId == node['parentId']) {
      throw const FormatException('هذا هو الأب الحالي للعنصر');
    }
    if (newParentId != null && wouldCycle(nodeId, newParentId, byId)) {
      throw const FormatException(
          'منع دورة مرجعية: لا يصبح العنصر أباً لنفسه أو لأحد أسلافه');
    }
    final time = (now ?? DateTime.now()).toUtc().toIso8601String();
    final next = [
      for (final n in nodes)
        if (n['id'] == nodeId)
          {...n, 'parentId': newParentId, 'updatedAt': time}
        else
          n
    ];
    final issues = AcademyCurriculum.validateAll(next, links);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return (nodes: next, links: links);
  }
}
