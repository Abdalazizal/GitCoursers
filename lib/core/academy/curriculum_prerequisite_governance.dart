import 'academy_curriculum.dart';

/// Read-only curriculum dependency inspection. Never grants learning access or
/// changes published records; server authorization remains a separate concern.
class CurriculumPrerequisiteGovernance {
  const CurriculumPrerequisiteGovernance._();

  /// Returns prerequisite IDs in a deterministic dependency-first order.
  /// Rejects malformed graphs rather than silently presenting a partial plan.
  static List<String> dependencyOrder({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) {
    final errors = AcademyCurriculum.validateAll(nodes, links);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final ids = nodes
        .where((n) => n['type'] == 'lesson' || n['type'] == 'skill')
        .map((n) => n['id'] as String)
        .toList()
      ..sort();
    final dependencies = <String, List<String>>{for (final id in ids) id: []};
    for (final link in links) {
      dependencies[link['afterId']]!.add(link['beforeId'] as String);
    }
    for (final values in dependencies.values) {
      values.sort();
    }
    final seen = <String>{};
    final ordered = <String>[];
    void visit(String id) {
      if (!seen.add(id)) return;
      for (final before in dependencies[id]!) {
        visit(before);
      }
      ordered.add(id);
    }

    for (final id in ids) {
      visit(id);
    }
    return List.unmodifiable(ordered);
  }

  /// All downstream lesson/skill IDs affected by withdrawing or revising [id].
  /// Traversal is iterative to avoid stack exhaustion on large imports.
  static List<String> affectedDependents({
    required String id,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
    bool publishedOnly = false,
  }) {
    final errors = AcademyCurriculum.validateAll(nodes, links);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final byId = {for (final node in nodes) node['id'] as String: node};
    if (!byId.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'Unknown node');
    }
    final next = <String, List<String>>{};
    for (final link in links) {
      next
          .putIfAbsent(link['beforeId'] as String, () => [])
          .add(link['afterId'] as String);
    }
    final visited = <String>{id};
    final pending = <String>[id];
    final affected = <String>[];
    while (pending.isNotEmpty) {
      final current = pending.removeLast();
      for (final dependent in next[current] ?? const <String>[]) {
        if (!visited.add(dependent)) continue;
        pending.add(dependent);
        final node = byId[dependent]!;
        if (!publishedOnly ||
            (node['status'] == 'published' && node['archived'] != true)) {
          affected.add(dependent);
        }
      }
    }
    affected.sort();
    return List.unmodifiable(affected);
  }

  /// Publication risks for approved items, including unpublished transitive
  /// requirements. The result is local advisory information, not an approval.
  static List<String> unpublishedRequirements({
    required String id,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) {
    final errors = AcademyCurriculum.validateAll(nodes, links);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final byId = {for (final node in nodes) node['id'] as String: node};
    if (!byId.containsKey(id)) {
      throw ArgumentError.value(id, 'id', 'Unknown node');
    }
    final incoming = <String, List<String>>{};
    for (final link in links) {
      incoming
          .putIfAbsent(link['afterId'] as String, () => [])
          .add(link['beforeId'] as String);
    }
    final seen = <String>{id};
    final pending = <String>[id];
    final missing = <String>[];
    while (pending.isNotEmpty) {
      for (final before in incoming[pending.removeLast()] ?? const <String>[]) {
        if (!seen.add(before)) continue;
        pending.add(before);
        final row = byId[before]!;
        if (row['archived'] == true || row['status'] != 'published') {
          missing.add(before);
        }
      }
    }
    missing.sort();
    return List.unmodifiable(missing);
  }
}
