import 'dart:convert';

import 'academy_domains.dart';

/// Deterministic, read-only governance audit for educational fields.
/// Results are advisory; publication and authorization must be enforced server-side.
class AcademyDomainGovernance {
  static List<Map<String, dynamic>> audit(List<Map<String, dynamic>> nodes) {
    final byId = <String, Map<String, dynamic>>{};
    for (final node in nodes) {
      final id = node['id'];
      if (id is String && id.isNotEmpty) byId.putIfAbsent(id, () => node);
    }
    final fields = nodes.where((n) => n['type'] == 'field').toList()
      ..sort((a, b) =>
          (a['id']?.toString() ?? '').compareTo(b['id']?.toString() ?? ''));
    final result = <Map<String, dynamic>>[];
    for (final field in fields) {
      final id = field['id']?.toString() ?? '';
      final issues = <String>[];
      final active = field['archived'] != true;
      if (active &&
          AcademyDomains.cleanOwner(field['scientificOwner']).isEmpty) {
        issues.add('missing_scientific_owner');
      }
      if (active && (field['title']?.toString().trim() ?? '').isEmpty) {
        issues.add('missing_title');
      }
      if (active &&
          field['status'] == 'published' &&
          AcademyDomains.publishIssues(field).isNotEmpty) {
        issues.add('published_without_owner');
      }
      final descendants = <Map<String, dynamic>>[];
      for (final node in nodes) {
        if (identical(node, field) || node['id'] == id) continue;
        var cursor = node['parentId']?.toString() ?? '';
        final visited = <String>{node['id']?.toString() ?? ''};
        while (cursor.isNotEmpty && visited.add(cursor)) {
          if (cursor == id) {
            descendants.add(node);
            break;
          }
          cursor = byId[cursor]?['parentId']?.toString() ?? '';
        }
      }
      final live = descendants.where((n) => n['archived'] != true).toList();
      if (!active && live.isNotEmpty) {
        issues.add('archived_field_has_active_children');
      }
      final unready = live
          .where((n) =>
              (n['type'] == 'lesson' || n['type'] == 'skill') &&
              (n['outcome']?.toString().trim() ?? '').isEmpty)
          .length;
      if (unready > 0) issues.add('missing_learning_outcomes');
      final drafts = live
          .where((n) => n['status'] == 'draft' || n['status'] == 'in_review')
          .length;
      if (active && field['status'] == 'published' && drafts > 0) {
        issues.add('published_field_contains_unreviewed_content');
      }
      result.add(<String, dynamic>{
        'id': id,
        'title': field['title']?.toString() ?? '',
        'archived': !active,
        'descendants': descendants.length,
        'activeDescendants': live.length,
        'unreviewedDescendants': drafts,
        'missingOutcomes': unready,
        'issues': issues,
        'readyForReview': active && issues.isEmpty,
      });
    }
    // Duplicate names are checked within the same parent, ignoring archived fields.
    for (final group in AcademyDomains.duplicateGroups(nodes)) {
      for (final row in result) {
        if (group.contains(row['id'])) {
          (row['issues'] as List<String>).add('duplicate_field_title');
          row['readyForReview'] = false;
        }
      }
    }
    return result;
  }

  static Map<String, dynamic> summary(List<Map<String, dynamic>> nodes) {
    final report = audit(nodes);
    return <String, dynamic>{
      'schema': 'academy-field-governance-v1',
      'readOnly': true,
      'total': report.length,
      'requiringAttention':
          report.where((r) => (r['issues'] as List).isNotEmpty).length,
      'fields': report,
    };
  }

  static String jsonExport(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert(summary(nodes));
}
