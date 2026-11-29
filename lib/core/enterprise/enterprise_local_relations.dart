import '../storage/local_store.dart';

/// Explicit local entity links for the institution hierarchy. Unsupported
/// foreign keys are NOT guessed or assumed to be enforced by these rules.
class EnterpriseLocalRelations {
  static const referenceModules = <String, String>{
    'organization_id': 'section_16_item_01',
    'campus_id': 'section_16_item_02',
    'class_id': 'section_16_item_03',
    'cohort_id': 'section_16_item_03',
  };

  static String? targetFor(String moduleId, String fieldKey) {
    final target = referenceModules[fieldKey];
    if (target == null || target == moduleId) return null;
    // Restrict these foreign keys to the institution hierarchy; another
    // module's organization_id is validated only if local records exist.
    return target;
  }

  static List<Map<String, String>> options(
      LocalStore store, String moduleId, String fieldKey) {
    final target = targetFor(moduleId, fieldKey);
    if (target == null) return [];
    final rows = store.readRecords('enterprise_drafts_v1_$target');
    final output = <Map<String, String>>[];
    for (final record in rows) {
      if (record['archivedAt'] != null || record['values'] is! Map) continue;
      final naturalKey = fieldKey == 'class_id' ? 'cohort_id' : fieldKey;
      final value =
          (record['values'] as Map)[naturalKey]?.toString().trim() ?? '';
      if (value.isNotEmpty) {
        output.add(
            {'value': value, 'title': record['title']?.toString() ?? value});
      }
    }
    return output;
  }

  static List<String> validateReferences({
    required LocalStore store,
    required String moduleId,
    required Map<String, String> values,
  }) {
    final issues = <String>[];
    for (final field in values.entries) {
      final target = targetFor(moduleId, field.key);
      if (target == null || field.value.trim().isEmpty) continue;
      try {
        final allowed = options(store, moduleId, field.key)
            .map((row) => row['value'])
            .toSet();
        if (!allowed.contains(field.value.trim())) {
          issues.add('المرجع ${field.key} غير موجود في السجل المحلي المرتبط');
        }
      } catch (_) {
        issues.add(
            'تعذّر التحقق من مرجع ${field.key}: أصل البيانات غير قابل للقراءة');
      }
    }
    return issues;
  }
}
