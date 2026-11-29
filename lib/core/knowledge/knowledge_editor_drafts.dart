/// Recoverable, local-only editing snapshots. These are not published summaries
/// and cannot change the version or visibility of a knowledge document.
class KnowledgeEditorDrafts {
  KnowledgeEditorDrafts._();

  static const key = 'knowledge_editor_drafts_v1';
  static const maxDrafts = 60;
  static const newId = '__new_summary__';

  static String forDocument(String? documentId) =>
      documentId == null ? newId : 'document:$documentId';

  static Map<String, dynamic> create(
      {required String draftId,
      required String title,
      required String markdown,
      required String folder,
      required String sourceRef,
      required List<String> tags,
      required int baseVersion,
      DateTime? now}) {
    final item = <String, dynamic>{
      'id': draftId,
      'schemaVersion': 1,
      'baseVersion': baseVersion,
      'title': title,
      'markdown': markdown,
      'folder': folder,
      'sourceRef': sourceRef,
      'tags': tags,
      'updatedAt': (now ?? DateTime.now()).toUtc().toIso8601String(),
    };
    final errors = validate([item]);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    return item;
  }

  static List<String> validate(List<Map<String, dynamic>> items) {
    if (items.length > maxDrafts) return ['عدد المسودات أكبر من المسموح'];
    final ids = <String>{};
    final issues = <String>[];
    const keys = {
      'id',
      'schemaVersion',
      'baseVersion',
      'title',
      'markdown',
      'folder',
      'sourceRef',
      'tags',
      'updatedAt'
    };
    for (final item in items) {
      final id = item['id'];
      if (item.keys.any((k) => !keys.contains(k)) ||
          id is! String ||
          (id != newId &&
              (!id.startsWith('document:') ||
                  id.length == 'document:'.length)) ||
          id.length > 160 ||
          id.isEmpty ||
          !ids.add(id)) {
        issues.add('معرّف مسودة مكرر أو غير صالح');
        continue;
      }
      if (item['schemaVersion'] != 1 ||
          item['baseVersion'] is! int ||
          (item['baseVersion'] as int) < 0 ||
          item['title'] is! String ||
          (item['title'] as String).length > 180 ||
          item['markdown'] is! String ||
          (item['markdown'] as String).length > 100000 ||
          item['folder'] is! String ||
          (item['folder'] as String).length > 80 ||
          item['sourceRef'] is! String ||
          (item['sourceRef'] as String).length > 1000 ||
          item['tags'] is! List ||
          (item['tags'] as List).length > 1000 ||
          (item['tags'] as List).any((t) => t is! String || t.length > 1000) ||
          item['updatedAt'] is! String ||
          DateTime.tryParse(item['updatedAt'] as String) == null) {
        issues.add('محتوى المسودة أو إصدارها غير صالح: $id');
      }
      if (id == newId && item['baseVersion'] != 0) {
        issues.add('مسودة الإنشاء لا ترتبط بإصدار منشور');
      }
      if (id != newId && item['baseVersion'] == 0) {
        issues.add('مسودة التحرير تفتقد إصدار المستند');
      }
    }
    return issues;
  }

  static List<Map<String, dynamic>> upsert(
      List<Map<String, dynamic>> existing, Map<String, dynamic> item) {
    final before = validate(existing), candidate = validate([item]);
    if (before.isNotEmpty) throw FormatException(before.first);
    if (candidate.isNotEmpty) throw FormatException(candidate.first);
    final next = <Map<String, dynamic>>[
      for (final row in existing)
        if (row['id'] != item['id']) row,
      Map<String, dynamic>.from(item),
    ];
    final issues = validate(next);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return next;
  }

  static List<Map<String, dynamic>> without(
      List<Map<String, dynamic>> existing, String draftId) {
    final issues = validate(existing);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    return [
      for (final row in existing)
        if (row['id'] != draftId) row
    ];
  }

  static Map<String, dynamic>? find(
      List<Map<String, dynamic>> items, String id) {
    final issues = validate(items);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    for (final item in items) {
      if (item['id'] == id) return item;
    }
    return null;
  }
}
