import '../export/safe_csv.dart';
import 'dart:convert';

import 'academy_curriculum.dart';
import 'academy_specializations.dart';
import 'curriculum_revisions.dart';
import '../storage/local_store.dart';

/// Offline-first specialization interchange. Never grants approval or publishing.
class AcademySpecializationImportService {
  static Map<String, dynamic> prepare(String payload,
      List<Map<String, dynamic>> existing, List<Map<String, dynamic>> links) {
    dynamic decoded;
    try {
      decoded = jsonDecode(payload);
    } catch (_) {
      return _invalid('invalid_json');
    }
    if (decoded is! Map ||
        decoded['format'] != 'shca-specializations-v1' ||
        decoded['specializations'] is! List) {
      return _invalid('invalid_envelope');
    }
    final rows = decoded['specializations'] as List;
    if (rows.length > 1000) return _invalid('batch_too_large');
    final rejected = <Map<String, dynamic>>[];
    final additions = <Map<String, dynamic>>[];
    final ids = existing.map((n) => n['id']).toSet();
    final parents = {
      for (final n in existing.where((n) => n['type'] == 'field')) n['id']: n
    };
    final titles = <String>{
      for (final n in existing
          .where((n) => n['type'] == 'discipline' && n['archived'] != true))
        '${n['parentId']}|${AcademySpecializations.normalizedTitle(n['title'])}',
    };
    final codes = <String>{
      for (final n in existing
          .where((n) => n['type'] == 'discipline' && n['archived'] != true))
        if ((n['specializationCode'] ?? '').toString().trim().isNotEmpty)
          n['specializationCode'].toString().trim().toLowerCase(),
    };
    for (var i = 0; i < rows.length; i++) {
      final raw = rows[i];
      if (raw is! Map) {
        rejected.add({'index': i, 'reason': 'invalid_row'});
        continue;
      }
      final id = raw['id'];
      final title = raw['title'];
      final parentId = raw['parentId'];
      if (id is! String ||
          id.trim().isEmpty ||
          id.length > 120 ||
          ids.contains(id)) {
        rejected.add({'index': i, 'reason': 'duplicate_or_invalid_id'});
        continue;
      }
      if (title is! String ||
          title.trim().isEmpty ||
          title.length > 180 ||
          parentId is! String ||
          parents[parentId] == null ||
          parents[parentId]?['archived'] == true) {
        rejected.add({'index': i, 'reason': 'invalid_title_or_parent'});
        continue;
      }
      final titleKey =
          '$parentId|${AcademySpecializations.normalizedTitle(title)}';
      final code =
          (raw['specializationCode'] ?? '').toString().trim().toLowerCase();
      if (titles.contains(titleKey) ||
          (code.isNotEmpty && codes.contains(code))) {
        rejected.add({'index': i, 'reason': 'duplicate_title_or_code'});
        continue;
      }
      final node = AcademyCurriculum.create(
          id: id,
          type: 'discipline',
          title: title,
          parentId: parentId,
          description:
              raw['description'] is String ? raw['description'] as String : '');
      for (final key in const [
        'specializationCode',
        'academicOwner',
        'specializationColor',
        'specializationReviewAt'
      ]) {
        if (raw.containsKey(key)) node[key] = raw[key];
      }
      for (final key in const [
        'specializationOutcomes',
        'specializationKeywords'
      ]) {
        if (raw.containsKey(key)) node[key] = raw[key];
      }
      final problems = AcademySpecializations.validateMetadata(node);
      if (problems.isNotEmpty) {
        rejected.add(
            {'index': i, 'reason': 'invalid_metadata', 'issues': problems});
        continue;
      }
      additions.add(node);
      ids.add(id);
      titles.add(titleKey);
      if (code.isNotEmpty) codes.add(code);
    }
    final combined = [...existing, ...additions];
    final issues = AcademyCurriculum.validateAll(combined, links);
    return {
      'accepted': additions,
      'rejected': rejected,
      'issues': issues,
      'ready': additions.isNotEmpty && rejected.isEmpty && issues.isEmpty,
      'combined': combined
    };
  }

  static Map<String, dynamic> _invalid(String reason) => {
        'accepted': <Map<String, dynamic>>[],
        'rejected': [
          {'reason': reason}
        ],
        'issues': <String>[],
        'ready': false,
      };

  static Future<int> commit(LocalStore store, String payload,
      {required bool canEdit,
      required String? expectedNodesRaw,
      String? expectedLinksRaw,
      String? expectedRevisionsRaw}) async {
    if (!canEdit) throw StateError('ليس لديك صلاحية التحرير المحلي');
    if (store.read(AcademyCurriculum.nodesKey) != expectedNodesRaw) {
      throw StateError('تغير المنهج؛ أعد المعاينة');
    }
    if (store.read(AcademyCurriculum.linksKey) != expectedLinksRaw ||
        store.read(CurriculumRevisions.key) != expectedRevisionsRaw) {
      throw StateError('تغيرت روابط المنهج أو إصداراته؛ أعد المعاينة');
    }
    final oldNodes = store.readRecords(AcademyCurriculum.nodesKey);
    final oldLinks = store.readRecords(AcademyCurriculum.linksKey);
    final oldRevisions = store.readRecords(CurriculumRevisions.key);
    CurriculumRevisions.validate(oldRevisions);
    final plan = prepare(payload, oldNodes, oldLinks);
    if (plan['ready'] != true) {
      throw StateError('فشل التحقق؛ لن يتم استيراد أي تخصص');
    }
    await store.writeRecordsBatch({
      AcademyCurriculum.nodesKey:
          (plan['combined'] as List).cast<Map<String, dynamic>>(),
      CurriculumRevisions.key: [
        ...oldRevisions,
        CurriculumRevisions.snapshot(
            oldNodes, oldLinks, 'استيراد تخصصات محلية كمسودات')
      ],
    }, expectedRaw: {
      AcademyCurriculum.nodesKey: expectedNodesRaw,
      AcademyCurriculum.linksKey: expectedLinksRaw,
      CurriculumRevisions.key: expectedRevisionsRaw,
    });
    return (plan['accepted'] as List).length;
  }

  static String exportJson(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert({
        'format': 'shca-specializations-v1',
        'specializations': [
          for (final n in nodes.where((n) => n['type'] == 'discipline'))
            {
              for (final key in const [
                'id',
                'title',
                'parentId',
                'description',
                'specializationCode',
                'academicOwner',
                'specializationColor',
                'specializationReviewAt',
                'specializationOutcomes',
                'specializationKeywords'
              ])
                if (n.containsKey(key)) key: n[key],
            }
        ],
      });

  static String exportCsv(List<Map<String, dynamic>> nodes) {
    const keys = [
      'id',
      'title',
      'parentId',
      'description',
      'specializationCode',
      'academicOwner'
    ];
    String cell(Object? value) => SafeCsv.cell(value);
    return '${keys.join(',')}\r\n${nodes.where((n) => n['type'] == 'discipline').map((n) => keys.map((k) => cell(n[k])).join(',')).join('\r\n')}';
  }

  static Map<String, int> analytics(List<Map<String, dynamic>> nodes) {
    final items = nodes.where((n) => n['type'] == 'discipline').toList();
    final audited = AcademySpecializations.audit(nodes);
    return {
      'total': items.length,
      'active': items.where((n) => n['archived'] != true).length,
      'archived': items.where((n) => n['archived'] == true).length,
      'published': items.where((n) => n['status'] == 'published').length,
      'requiringAttention':
          audited.where((n) => (n['issues'] as List).isNotEmpty).length,
      'withoutOwner': items
          .where((n) => (n['academicOwner'] ?? '').toString().trim().isEmpty)
          .length,
    };
  }
}
