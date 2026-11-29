/// Offline-first curriculum graph. Nodes refer to workspace records by stable IDs.
class LearningGraph {
  static const levels = [
    'قطاع معرفي',
    'تخصص',
    'مسار',
    'دورة',
    'وحدة',
    'درس',
    'نشاط تطبيقي',
    'تقييم',
    'كفاءة'
  ];
  static const key = 'stage3_learning_graph';

  static List<String> validate(List<Map<String, dynamic>> nodes) {
    final errors = <String>[];
    final byId = <String, Map<String, dynamic>>{};
    for (final node in nodes) {
      final id = node['id']?.toString() ?? '';
      final title = node['title']?.toString().trim() ?? '';
      final level = node['level'];
      if (id.isEmpty || byId.containsKey(id)) {
        errors.add('معرّف مفقود أو مكرر: $id');
      }
      if (title.isEmpty) errors.add('عنوان فارغ: $id');
      if (level is! int || level < 0 || level >= levels.length) {
        errors.add('مستوى غير صالح: $id');
      }
      byId[id] = node;
    }
    for (final node in nodes) {
      final id = node['id']?.toString() ?? '';
      final raw = node['prerequisites'];
      if (raw == null) continue;
      if (raw is! List) {
        errors.add('متطلبات غير صالحة: $id');
        continue;
      }
      if (raw.any((e) => e.toString() == id)) errors.add('متطلب ذاتي: $id');
    }
    final prereqs = prerequisiteMap(nodes);
    for (final id in prereqs.keys) {
      if (reachesPrerequisite(prereqs, id, id)) {
        errors.add('متطلبات دائرية: $id');
      }
    }
    for (final node in nodes) {
      final id = node['id']?.toString() ?? '';
      final parent = node['parentId']?.toString() ?? '';
      if (parent.isEmpty) continue;
      if (!byId.containsKey(parent)) {
        errors.add('أب غير موجود: $id');
        continue;
      }
      if (parent == id) {
        errors.add('علاقة دائرية: $id');
        continue;
      }
      final level = node['level'];
      final parentLevel = byId[parent]!['level'];
      if (level is int && parentLevel is int && parentLevel >= level) {
        errors.add('يجب أن يكون مستوى الأصل أعلى: $id');
      }
      final seen = <String>{id};
      var cursor = parent;
      while (cursor.isNotEmpty && byId.containsKey(cursor)) {
        if (!seen.add(cursor)) {
          errors.add('علاقة دائرية: $id');
          break;
        }
        cursor = byId[cursor]!['parentId']?.toString() ?? '';
      }
    }
    return errors;
  }

  /// Node id -> prerequisite ids, read from the optional `prerequisites` list of each node.
  static Map<String, List<String>> prerequisiteMap(
      List<Map<String, dynamic>> nodes) {
    final map = <String, List<String>>{};
    for (final node in nodes) {
      final raw = node['prerequisites'];
      if (raw is! List) continue;
      map[node['id']?.toString() ?? ''] = [for (final e in raw) e.toString()];
    }
    return map;
  }

  /// True when [target] is reachable from [from] by following prerequisites.
  static bool reachesPrerequisite(
      Map<String, List<String>> prereqs, String from, String target,
      [Set<String>? seen]) {
    final visited = seen ?? <String>{};
    for (final next in prereqs[from] ?? const <String>[]) {
      if (next == target) return true;
      if (visited.add(next) &&
          reachesPrerequisite(prereqs, next, target, visited)) {
        return true;
      }
    }
    return false;
  }

  static List<Map<String, dynamic>> descendants(
      List<Map<String, dynamic>> nodes, String id) {
    final result = <Map<String, dynamic>>[];
    final visited = <String>{id};
    var frontier = <String>{id};
    while (frontier.isNotEmpty) {
      final next = <String>{};
      for (final node in nodes) {
        final nodeId = node['id']?.toString() ?? '';
        if (frontier.contains(node['parentId']) && visited.add(nodeId)) {
          result.add(node);
          next.add(nodeId);
        }
      }
      frontier = next;
    }
    return result;
  }
}
