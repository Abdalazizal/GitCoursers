import 'dart:convert';

import 'academy_curriculum.dart';
import 'curriculum_prerequisite_governance.dart';

/// Immutable local review evidence. This is NOT a server-side approval or
/// an authorization token; authoritative approval must happen on the backend.
class CurriculumReviewPacket {
  const CurriculumReviewPacket._();

  static dynamic _canonical(dynamic value) {
    if (value is Map) {
      final keys = value.keys.map((key) => key.toString()).toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    if (value is List) return value.map(_canonical).toList();
    return value;
  }

  /// Stable across map insertion order and list ordering. Sorting node/link
  /// records by ID makes equivalent exports produce identical evidence.
  static String snapshot({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) {
    final issues = AcademyCurriculum.validateAll(nodes, links);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    List<Map<String, dynamic>> sorted(List<Map<String, dynamic>> items) => [
          ...items
        ]..sort((a, b) => (a['id'] as String).compareTo(b['id'] as String));
    return jsonEncode(
        _canonical({'nodes': sorted(nodes), 'links': sorted(links)}));
  }

  /// A proposed review is stale when either nodes or prerequisite links change.
  static bool isStale({
    required String reviewedSnapshot,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) =>
      reviewedSnapshot != snapshot(nodes: nodes, links: links);

  /// Creates read-only evidence with the complete transitive impact of edits.
  /// Does not change publication status or grant permissions.
  static Map<String, dynamic> prepare({
    required String targetId,
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) {
    final ordered = CurriculumPrerequisiteGovernance.dependencyOrder(
        nodes: nodes, links: links);
    final byId = {for (final node in nodes) node['id'] as String: node};
    if (!byId.containsKey(targetId)) {
      throw ArgumentError.value(
          targetId, 'targetId', 'Unknown curriculum node');
    }
    return Map.unmodifiable({
      'schemaVersion': 1,
      'targetId': targetId,
      'snapshot': snapshot(nodes: nodes, links: links),
      'dependencyOrder': ordered,
      'affectedDependents': CurriculumPrerequisiteGovernance.affectedDependents(
          id: targetId, nodes: nodes, links: links),
      'unpublishedRequirements':
          CurriculumPrerequisiteGovernance.unpublishedRequirements(
              id: targetId, nodes: nodes, links: links),
      'requiresServerApproval': true,
    });
  }
}
