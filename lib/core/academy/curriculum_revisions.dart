import 'dart:convert';
import 'academy_curriculum.dart';

class CurriculumRevisions {
  static const key = 'academy_curriculum_revisions_v1';
  static Map<String, dynamic> snapshot(List<Map<String, dynamic>> nodes,
      List<Map<String, dynamic>> links, String reason,
      {DateTime? now}) {
    final time = now ?? DateTime.now();
    final bundle = AcademyCurriculum.exportBundle(nodes, links);
    AcademyCurriculum.readBundle(
        bundle); // Keep every saved revision restorable.
    return {
      'id': 'revision:${time.microsecondsSinceEpoch}',
      'at': time.toUtc().toIso8601String(),
      'reason': reason,
      'bundle': bundle
    };
  }

  static Map<String, dynamic> edit(
      Map<String, dynamic> old, Map<String, dynamic> changed) {
    if (old['status'] == 'published') {
      throw StateError('اسحب العنصر المنشور إلى المراجعة قبل تعديل محتواه');
    }
    return {
      ...changed,
      'id': old['id'],
      'type': old['type'],
      'status': 'draft',
      'updatedAt': DateTime.now().toUtc().toIso8601String()
    };
  }

  static void validate(List<Map<String, dynamic>> rows) {
    final ids = <String>{};
    for (final r in rows) {
      if (r['id'] is! String ||
          !ids.add(r['id']) ||
          r['bundle'] is! String ||
          r['reason'] is! String ||
          DateTime.tryParse(r['at']?.toString() ?? '') == null) {
        throw const FormatException('سجل إصدارات غير صالح');
      }
      AcademyCurriculum.readBundle(r['bundle']);
    }
  }

  static AcademyImport restore(Map<String, dynamic> row) =>
      AcademyCurriculum.readBundle(row['bundle'] as String);
  static String export(List<Map<String, dynamic>> rows) =>
      jsonEncode({'kind': 'academy_revision_archive', 'versions': rows});
}
