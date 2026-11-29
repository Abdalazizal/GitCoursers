import 'dart:convert';

import 'academy_curriculum.dart';
import 'academy_domain_extensions.dart';
import 'academy_domains.dart';
import '../storage/local_store.dart';

/// Local-only, all-or-nothing domain import. Does not publish or approve domains.
class AcademyDomainImportService {
  static Map<String, dynamic> prepare(String payload,
      List<Map<String, dynamic>> existing, List<Map<String, dynamic>> links) {
    final preview = AcademyDomainExtensions.importPreview(payload, existing);
    final rejected = (preview['rejected'] as List).toList();
    final accepted = (preview['accepted'] as List).cast<Map<String, dynamic>>();
    final additions = <Map<String, dynamic>>[];
    for (final row in accepted) {
      if (AcademyDomains.createConflict([...existing, ...additions],
              title: row['title'].toString(), parentId: null) !=
          null) {
        rejected.add({'id': row['id'], 'reason': 'duplicate_title'});
        continue;
      }
      // Deliberately whitelist fields. Imported approval/publish flags are ignored.
      final node = AcademyCurriculum.create(
          id: row['id'] as String,
          type: 'field',
          title: row['title'] as String,
          description:
              row['description'] is String ? row['description'] as String : '');
      if (row['scientificOwner'] is String) {
        node['scientificOwner'] = row['scientificOwner'];
      }
      additions.add(node);
    }
    final combined = [...existing, ...additions];
    final issues = AcademyCurriculum.validateAll(combined, links);
    return {
      'accepted': additions,
      'rejected': rejected,
      'issues': issues,
      'ready': additions.isNotEmpty && rejected.isEmpty && issues.isEmpty,
      'combined': combined,
    };
  }

  /// Compare-and-set is performed within LocalStore's write queue.
  static Future<int> commit(LocalStore store, String payload,
      {required bool canEdit, required String? expectedNodesRaw}) async {
    if (!canEdit) throw StateError('ليس لديك صلاحية التحرير المحلي');
    final current = store.read(AcademyCurriculum.nodesKey);
    if (current != expectedNodesRaw) {
      throw StateError('تغير المنهج؛ أعد المعاينة');
    }
    final nodes = store.readRecords(AcademyCurriculum.nodesKey);
    final links = store.readRecords(AcademyCurriculum.linksKey);
    final plan = prepare(payload, nodes, links);
    if (plan['ready'] != true) {
      throw StateError('فشل التحقق؛ لن يتم استيراد أي سجل');
    }
    await store.writeRecordsBatch({
      AcademyCurriculum.nodesKey:
          (plan['combined'] as List).cast<Map<String, dynamic>>(),
    }, expectedRaw: {
      AcademyCurriculum.nodesKey: expectedNodesRaw
    });
    return (plan['accepted'] as List).length;
  }

  static String exportFields(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert({
        'format': 'shca-domains-v1',
        'domains': [
          for (final node in nodes)
            if (node['type'] == 'field')
              {
                'id': node['id'],
                'title': node['title'],
                'type': 'field',
                'description': node['description'] ?? '',
                'scientificOwner': node['scientificOwner'] ?? '',
              }
        ],
      });

  static Map<String, int> analytics(List<Map<String, dynamic>> nodes) {
    final fields = nodes.where((e) => e['type'] == 'field').toList();
    return {
      'total': fields.length,
      'active': fields.where((e) => e['archived'] != true).length,
      'archived': fields.where((e) => e['archived'] == true).length,
      'draft': fields.where((e) => e['status'] == 'draft').length,
      'inReview': fields.where((e) => e['status'] == 'in_review').length,
      'published': fields.where((e) => e['status'] == 'published').length,
      'withoutOwner': fields
          .where((e) => (e['scientificOwner']?.toString().trim() ?? '').isEmpty)
          .length,
    };
  }
}
