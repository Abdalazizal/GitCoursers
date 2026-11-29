import 'dart:convert';
import 'academy_curriculum.dart';
import 'academy_specializations.dart';
import 'academy_domain_governance.dart';

/// Read-only joint review of educational fields and specializations.
/// This does not grant server-side authorization or approval.
class AcademyDualGovernance {
  static List<Map<String, dynamic>> rows(List<Map<String, dynamic>> nodes,
      {String query = '', String severity = 'all'}) {
    final domainAudit = AcademyDomainGovernance.summary(nodes);
    final domainRows = (domainAudit['fields'] is List)
        ? domainAudit['fields'] as List
        : const [];
    final result = <Map<String, dynamic>>[];
    for (final raw in domainRows) {
      if (raw is! Map) continue;
      final row = Map<String, dynamic>.from(raw);
      final issues = row['issues'] is List ? (row['issues'] as List) : const [];
      result.add({
        'kind': 'field',
        'id': '${row['id'] ?? ''}',
        'title': '${row['title'] ?? ''}',
        'issues': issues.map((e) => '$e').toList(),
        'severity': issues.isEmpty ? 'ok' : 'attention'
      });
    }
    for (final row in AcademySpecializations.audit(nodes)) {
      final issues = (row['issues'] as List).map((e) => '$e').toList();
      result.add({
        'kind': 'discipline',
        'id': row['id'],
        'title': row['title'] ?? '',
        'fieldId': row['fieldId'],
        'trackCount': row['trackCount'],
        'issues': issues,
        'severity': issues.any((e) =>
                e == 'missing_parent_field' ||
                e == 'duplicate_specialization_code' ||
                e == 'active_under_archived_field')
            ? 'high'
            : issues.isEmpty
                ? 'ok'
                : 'attention'
      });
    }
    final q = query.trim().toLowerCase();
    return result
        .where((r) =>
            (severity == 'all' || r['severity'] == severity) &&
            (q.isEmpty ||
                '${r['title']} ${r['id']} ${r['kind']}'
                    .toLowerCase()
                    .contains(q)))
        .toList()
      ..sort((a, b) {
        const rank = {'high': 0, 'attention': 1, 'ok': 2};
        final order =
            (rank[a['severity']] ?? 3).compareTo(rank[b['severity']] ?? 3);
        return order != 0 ? order : '${a['id']}'.compareTo('${b['id']}');
      });
  }

  static Map<String, dynamic> export(List<Map<String, dynamic>> nodes) {
    final report = rows(nodes);
    return {
      'schema': 'academy-dual-governance-v1',
      'readOnly': true,
      'total': report.length,
      'high': report.where((r) => r['severity'] == 'high').length,
      'requiringAttention': report.where((r) => r['issues'].isNotEmpty).length,
      'records': report
    };
  }

  static String jsonExport(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert(export(nodes));

  /// Safe preview only. A commit must go through the curriculum store's
  /// optimistic concurrency and validation transaction.
  static Map<String, dynamic> archivePreview(
      List<Map<String, dynamic>> nodes, String id) {
    final byId = {for (final n in nodes) '${n['id']}': n};
    final target = byId[id];
    if (target == null || !{'field', 'discipline'}.contains(target['type'])) {
      return {
        'allowed': false,
        'reason': 'unknown_target',
        'descendants': <String>[]
      };
    }
    final descendants = <String>[];
    final queue = <String>[id];
    final seen = <String>{id};
    while (queue.isNotEmpty) {
      final current = queue.removeAt(0);
      for (final child in nodes.where((n) => n['parentId'] == current)) {
        final childId = '${child['id']}';
        if (seen.add(childId)) {
          queue.add(childId);
          if (child['archived'] != true) descendants.add(childId);
        }
      }
    }
    return {
      'allowed': descendants.isEmpty,
      'reason':
          descendants.isEmpty ? 'no_active_descendants' : 'active_descendants',
      'descendants': descendants
    };
  }

  static List<String> validateWholeTree(List<Map<String, dynamic>> nodes) =>
      AcademyCurriculum.validateNodes(nodes);
}
