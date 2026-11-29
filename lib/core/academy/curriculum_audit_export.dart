import 'dart:convert';

import 'academy_curriculum.dart';
import 'curriculum_quality.dart';
import 'curriculum_publication.dart';

/// Deterministic, read-only local curriculum quality evidence. No student
/// progress, personal information or assessment scores are exported.
class CurriculumAuditExport {
  const CurriculumAuditExport._();

  static Map<String, dynamic> build({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) {
    final errors = AcademyCurriculum.validateAll(nodes, links);
    if (errors.isNotEmpty) {
      return {
        'schemaVersion': 1,
        'kind': 'local_curriculum_quality',
        'valid': false,
        'errors': errors,
        'items': <Map<String, dynamic>>[],
      };
    }
    final sorted = [...nodes]
      ..sort((a, b) => a['id'].toString().compareTo(b['id'].toString()));
    final items = <Map<String, dynamic>>[];
    var issuesCount = 0;
    var ready = 0;
    for (final node in sorted) {
      final issues = CurriculumQuality.nodeIssues(node, nodes, links);
      final publication = node['status'] == 'approved'
          ? CurriculumPublication.issues(node: node, nodes: nodes, links: links)
          : <String>[];
      issuesCount += issues.length;
      if (node['status'] == 'approved' && publication.isEmpty) ready++;
      items.add({
        'id': node['id'].toString(),
        'type': node['type'].toString(),
        'status': node['status'].toString(),
        'archived': node['archived'] == true,
        'qualityIssues': issues,
        'publicationIssues': publication,
      });
    }
    return {
      'schemaVersion': 1,
      'kind': 'local_curriculum_quality',
      'valid': true,
      'summary': {
        'nodes': nodes.length,
        'links': links.length,
        'qualityIssues': issuesCount,
        'locallyReadyForPublication': ready,
        'status': CurriculumQuality.statusCounts(nodes),
      },
      'items': items,
      'notice':
          'فحص محلي فقط؛ لا يثبت الاعتماد المؤسسي أو صحة الترخيص أو الإتقان.',
    };
  }

  static String encode({
    required List<Map<String, dynamic>> nodes,
    required List<Map<String, dynamic>> links,
  }) =>
      const JsonEncoder.withIndent('  ')
          .convert(build(nodes: nodes, links: links));
}
