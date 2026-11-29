import 'dart:convert';
import 'academy_curriculum.dart';

/// Strict, local-authoring-only preview. Never grants server publication rights.
enum CurriculumImportPolicy { addOnly, failOnConflict, updateDrafts }

class CurriculumImportPlan {
  const CurriculumImportPlan(
      {required this.result,
      required this.newNodes,
      required this.newLinks,
      required this.updatedDrafts,
      required this.skipped,
      required this.conflicts,
      required this.blockers});
  final AcademyImport result;
  final int newNodes, newLinks, updatedDrafts, skipped;
  final List<String> conflicts, blockers;
  bool get ready => blockers.isEmpty;
}

class CurriculumImportGovernance {
  static const auditKey = 'academy_curriculum_import_audit_v657';
  static const maxAuditRecords = 100;

  /// Incoming bundle may be an export from a DIFFERENT app/account. It must
  /// never carry approval, publication, archiving, identity or role authority.
  static AcademyImport quarantine(AcademyImport input, {DateTime? now}) {
    final stamp = (now ?? DateTime.now()).toUtc().toIso8601String();
    final rows = <Map<String, dynamic>>[];
    for (final node in input.nodes) {
      final cleaned = Map<String, dynamic>.from(node);
      for (final key in const [
        'approvedBy',
        'reviewedBy',
        'publishedBy',
        'approvedAt',
        'publishedAt',
        'approvalReceipt',
        'permissionGrants',
        'isAdministrator',
        'ownerUid',
        'lastEditorUid',
        'lastReviewerUid',
        'auditDigest',
        'importAuthority',
      ]) {
        cleaned.remove(key);
      }
      cleaned['status'] = 'draft';
      cleaned['archived'] = false;
      cleaned['createdAt'] = stamp;
      cleaned['updatedAt'] = stamp;
      rows.add(cleaned);
    }
    final result = AcademyImport(
        nodes: rows,
        links: [for (final l in input.links) Map<String, dynamic>.from(l)]);
    // CSV/XLSX files often contain just one branch whose parent is already
    // present locally. Validate combined ancestry in plan(), not here.
    return result;
  }

  static CurriculumImportPlan plan(
      {required AcademyImport current,
      required AcademyImport incoming,
      CurriculumImportPolicy policy = CurriculumImportPolicy.addOnly}) {
    if (incoming.nodes.length > AcademyCurriculum.maxNodes ||
        incoming.links.length > AcademyCurriculum.maxLinks) {
      throw const FormatException('الملف يتجاوز الحد الأقصى للمنهج');
    }
    final incomingNodeIds = <String>{}, incomingLinkIds = <String>{};
    for (final item in incoming.nodes) {
      final id = item['id'];
      if (id is! String ||
          id.isEmpty ||
          !incomingNodeIds.add(id) ||
          !AcademyCurriculum.nodeTypes.contains(item['type'])) {
        throw const FormatException('معرّف مكرر أو نوع غير صالح داخل الملف');
      }
    }
    for (final link in incoming.links) {
      final id = link['id'];
      if (id is! String || id.isEmpty || !incomingLinkIds.add(id)) {
        throw const FormatException('رابط مكرر أو غير صالح داخل الملف');
      }
    }
    final original =
        AcademyCurriculum.validateAll(current.nodes, current.links);
    if (original.isNotEmpty) {
      throw FormatException('المنهج الحالي غير سليم: ${original.first}');
    }
    final indexed = {for (final n in current.nodes) n['id'].toString(): n};
    final existingLinks = {
      for (final l in current.links) l['id'].toString(): l
    };
    final newNodes = <Map<String, dynamic>>[],
        changed = <Map<String, dynamic>>[];
    final conflicts = <String>[], blockers = <String>[];
    var ignored = 0;
    for (final row in incoming.nodes) {
      final id = row['id'].toString(), old = indexed[id];
      if (old == null) {
        newNodes.add(row);
        continue;
      }
      // The imported timestamps and review state must never overwrite the
      // source-of-truth. Compare only authored content for conflict reporting.
      const ignore = {'createdAt', 'updatedAt', 'status', 'archived'};
      final names = {...old.keys, ...row.keys}..removeAll(ignore);
      final modified =
          names.any((k) => jsonEncode(old[k]) != jsonEncode(row[k]));
      if (!modified) {
        ignored++;
        continue;
      }
      conflicts.add('عنصر: $id');
      if (policy == CurriculumImportPolicy.failOnConflict) {
        blockers.add('تعارض معرف: $id');
        continue;
      }
      if (policy == CurriculumImportPolicy.updateDrafts) {
        if (old['status'] != 'draft' ||
            old['archived'] != false ||
            old['type'] != row['type'] ||
            old['parentId'] != row['parentId']) {
          blockers
              .add('غير مسموح باستبدال عنصر منشور أو تغيير الهوية/الأب: $id');
          continue;
        }
        changed.add({
          ...row,
          'id': old['id'],
          'type': old['type'],
          'parentId': old['parentId'],
          'status': 'draft',
          'archived': false,
          'createdAt': old['createdAt']
        });
      } else {
        ignored++;
      }
    }
    final newLinks = <Map<String, dynamic>>[];
    for (final link in incoming.links) {
      final id = link['id'].toString(), old = existingLinks[id];
      if (old == null) {
        newLinks.add(link);
        continue;
      }
      if (old['beforeId'] != link['beforeId'] ||
          old['afterId'] != link['afterId']) {
        conflicts.add('رابط: $id');
        if (policy != CurriculumImportPolicy.addOnly) {
          blockers.add('لا يجوز استبدال رابط موجود بالاستيراد: $id');
        }
      }
      ignored++;
    }
    // Semantic duplicates are reported even when their IDs differ. Never
    // auto-merge two educational records based on a title alone.
    final knownNames = <String, String>{};
    String nameKey(Map<String, dynamic> row) =>
        '${row['type']}|${row['parentId']}|${AcademyCurriculum.normalizeText(row['title']?.toString() ?? '')}';
    for (final row in current.nodes) {
      knownNames.putIfAbsent(nameKey(row), () => row['id'].toString());
    }
    for (final row in newNodes) {
      final key = nameKey(row), other = knownNames[key];
      if (other != null && other != row['id']) {
        blockers.add('عنوان متكرر بمُعرّف مختلف: ${row['id']} مع $other');
      } else {
        knownNames[key] = row['id'].toString();
      }
    }
    final updatedIds = {for (final r in changed) r['id']};
    final result = AcademyImport(nodes: [
      for (final old in current.nodes)
        if (updatedIds.contains(old['id']))
          changed.firstWhere((n) => n['id'] == old['id'])
        else
          old,
      ...newNodes,
    ], links: [
      ...current.links,
      ...newLinks
    ]);
    final issues = AcademyCurriculum.validateAll(result.nodes, result.links);
    blockers.addAll(issues);
    return CurriculumImportPlan(
        result: result,
        newNodes: newNodes.length,
        newLinks: newLinks.length,
        updatedDrafts: changed.length,
        skipped: ignored,
        conflicts: List.unmodifiable(conflicts),
        blockers: List.unmodifiable(blockers));
  }

  static List<Map<String, dynamic>> appendAudit(
      List<Map<String, dynamic>> old, Map<String, dynamic> entry) {
    if (old.any((row) => row['id'] == entry['id'])) {
      throw StateError('عملية استيراد مكررة');
    }
    final rows = [
      ...old,
      {...entry, 'at': DateTime.now().toUtc().toIso8601String()}
    ];
    return rows.length > maxAuditRecords
        ? rows.sublist(rows.length - maxAuditRecords)
        : rows;
  }
}
