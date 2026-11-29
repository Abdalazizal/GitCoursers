import '../storage/local_store.dart';

/// Local integrity constraints for an editable institutional planning model.
/// These rules deliberately do not grant real institutional access rights.
class InstitutionLocalRules {
  static const organizations = 'enterprise_drafts_v1_section_16_item_01';
  static const campuses = 'enterprise_drafts_v1_section_16_item_02';

  static List<String> validate({
    required LocalStore store,
    required String moduleId,
    required Map<String, String> values,
    String? editingId,
  }) {
    final problems = <String>[];
    if (editingId != null && moduleId == 'section_16_item_01') {
      final old = store
          .readRecords(organizations)
          .where((r) => r['id'] == editingId)
          .firstOrNull;
      final oldId = old?['values'] is Map
          ? (old!['values'] as Map)['organization_id']?.toString()
          : null;
      if (oldId != null &&
          oldId != values['organization_id'] &&
          store.readRecords(campuses).any((r) =>
              r['archivedAt'] == null &&
              r['values'] is Map &&
              (r['values'] as Map)['organization_id']?.toString() == oldId)) {
        problems.add('لا يمكن تغيير هوية مؤسسة لها فروع مرتبطة');
      }
    }
    if (editingId != null && moduleId == 'section_16_item_02') {
      final old = store
          .readRecords(campuses)
          .where((r) => r['id'] == editingId)
          .firstOrNull;
      final oldId = old?['values'] is Map
          ? (old!['values'] as Map)['campus_id']?.toString()
          : null;
      if (oldId != null &&
          oldId != values['campus_id'] &&
          store.readRecords(campuses).any((r) =>
              r['id'] != editingId &&
              r['archivedAt'] == null &&
              r['values'] is Map &&
              (r['values'] as Map)['parent_id']?.toString() == oldId)) {
        problems.add('لا يمكن تغيير معرّف فرع له فروع تابعة');
      }
    }
    if (moduleId == 'section_16_item_01') {
      if ((values['organization_id'] ?? '').trim().isEmpty) {
        problems.add('معرّف المؤسسة مطلوب');
      }
      if ((values['display_name'] ?? '').trim().isEmpty &&
          (values['legal_name'] ?? '').trim().isEmpty) {
        problems.add('يجب إدخال اسم المؤسسة الظاهر أو القانوني');
      }
    }
    if (moduleId == 'section_16_item_02') {
      final campusId = (values['campus_id'] ?? '').trim();
      final orgId = (values['organization_id'] ?? '').trim();
      final parentId = (values['parent_id'] ?? '').trim();
      if (campusId.isEmpty) problems.add('معرّف الفرع مطلوب');
      if (orgId.isEmpty) problems.add('معرّف المؤسسة المرجعية مطلوب');
      if (parentId.isNotEmpty) {
        if (parentId == campusId) {
          problems.add('لا يمكن جعل الفرع تابعاً لنفسه');
        }
        final rows = store.readRecords(campuses);
        final active = <String, Map<String, dynamic>>{};
        for (final row in rows) {
          if (row['archivedAt'] != null || row['values'] is! Map) continue;
          final data = row['values'] as Map;
          final key = data['campus_id']?.toString().trim() ?? '';
          if (key.isNotEmpty && row['id'] != editingId) active[key] = row;
        }
        if (!active.containsKey(parentId)) {
          problems.add('الفرع الرئيسي غير موجود في سجلات الفروع المحلية');
        } else {
          final seen = <String>{campusId};
          var current = parentId;
          while (current.isNotEmpty) {
            if (!seen.add(current)) {
              problems.add('الربط يكوّن حلقة في شجرة الفروع');
              break;
            }
            final row = active[current];
            if (row == null) break;
            final item = row['values'] as Map;
            if (item['organization_id']?.toString() != orgId) {
              problems.add('لا يمكن ربط فرع بمؤسسة أخرى');
              break;
            }
            current = item['parent_id']?.toString().trim() ?? '';
          }
        }
      }
    }
    if (moduleId == 'section_16_item_03') {
      final amount = num.tryParse((values['capacity'] ?? '').trim());
      if (amount != null && (amount <= 0 || amount != amount.roundToDouble())) {
        problems.add('سعة الفصل يجب أن تكون عدداً صحيحاً أكبر من صفر');
      }
    }
    return problems;
  }

  static List<String> archiveIssues({
    required LocalStore store,
    required String moduleId,
    required Map<String, dynamic> record,
  }) {
    if (record['archivedAt'] != null || record['values'] is! Map) return [];
    final values = record['values'] as Map;
    if (moduleId == 'section_16_item_01') {
      final id = values['organization_id']?.toString() ?? '';
      if (id.isEmpty) return [];
      if (store.readRecords(campuses).any((row) =>
          row['archivedAt'] == null &&
          row['values'] is Map &&
          (row['values'] as Map)['organization_id']?.toString() == id)) {
        return ['أرشف الفروع المرتبطة بهذه المؤسسة أولاً'];
      }
    }
    if (moduleId == 'section_16_item_02') {
      final id = values['campus_id']?.toString() ?? '';
      if (id.isEmpty) return [];
      if (store.readRecords(campuses).any((row) =>
          row['id'] != record['id'] &&
          row['archivedAt'] == null &&
          row['values'] is Map &&
          (row['values'] as Map)['parent_id']?.toString() == id)) {
        return ['انقل الفروع التابعة أو أرشفها قبل أرشفة الفرع الرئيسي'];
      }
    }
    return [];
  }
}
