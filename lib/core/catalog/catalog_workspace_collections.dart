import 'dart:convert';
import '../storage/local_store.dart';
import 'section_repository.dart';
import '../enterprise/requirement_tracker.dart';
import '../learning/review_policy.dart';

/// Locates the per-child workspaces created by the catalog. This prevents
/// generic section notes, project records and resources from being omitted
/// from portable/cloud backups when new sections are added dynamically.
class CatalogWorkspaceCollections {
  static const maxChildren = 2000;
  static String key(String section, String child) =>
      'section_content_${section}_$child';

  static List<String> keysFor(List<Map<String, dynamic>> sections) {
    final keys = <String>{};
    for (final section in sections) {
      final sectionId = section['id'];
      if (sectionId is! String || sectionId.isEmpty) continue;
      if (section['children'] is! List) continue;
      for (final child in section['children'] as List) {
        if (child is! Map || child['id'] is! String) continue;
        final id = child['id'] as String;
        if (id.isEmpty) continue;
        keys.add(key(sectionId, id));
        if (child['kind'] == 'enterprise_workflow') {
          keys.add('enterprise_drafts_v1_$id');
          keys.add('enterprise_field_settings_v1_$id');
        }
        if (keys.length > maxChildren - 2) {
          throw const FormatException(
              'عدد أقسام النسخ أكبر من الحد؛ لم تُنشأ نسخة ناقصة');
        }
      }
    }
    keys.add(RequirementTracker.key);
    keys.add(ReviewPolicy.key);
    return keys.toList();
  }

  static Future<List<String>> localKeys(LocalStore store) async =>
      keysFor(await SectionRepository(store).load());

  static Future<Map<String, List<Map<String, dynamic>>>> localData(
      LocalStore store) async {
    final keys = await localKeys(store);
    // Fail loudly instead of silently losing unreadable content during backup.
    return {for (final k in keys) k: store.readRecords(k)};
  }

  /// Whitelist only keys linked to actual section IDs in the imported catalog.
  /// This also restores records for sections added on a different device.
  static Future<List<String>> importKeys(
      LocalStore store, String payload) async {
    final local = await localKeys(store);
    final extra = <String>{...local};
    final decoded = jsonDecode(payload);
    if (decoded is! Map || decoded['collections'] is! Map) return local;
    final all = decoded['collections'] as Map;
    final rawCatalog = all[SectionRepository.key];
    if (rawCatalog is! List) return local;
    final catalog = <Map<String, dynamic>>[];
    for (final section in rawCatalog) {
      if (section is! Map) return local;
      catalog.add(Map<String, dynamic>.from(section));
    }
    if (SectionRepository.check(catalog).isNotEmpty) return local;
    extra.addAll(keysFor(catalog));
    return extra.take(maxChildren * 2).toList();
  }
}
