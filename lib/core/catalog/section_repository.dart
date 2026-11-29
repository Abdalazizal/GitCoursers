import 'dart:convert';
import 'package:flutter/services.dart';
import '../storage/local_store.dart';
import 'section_style.dart';
import 'enterprise_catalog_expansion.dart';

/// Sections are data, not compiled routes. Seed data is copied once.
class SectionRepository {
  SectionRepository(this.store);
  final LocalStore store;
  static const key = 'catalog_sections_v1';
  Future<List<Map<String, dynamic>>> load() async {
    final stored = store.read(key);
    final List<Map<String, dynamic>> sections;
    if (stored != null) {
      // Do not discard a malformed store; the user may need recovery.
      sections = _decode(stored);
    } else {
      final raw = await rootBundle.loadString('assets/data/sections_seed.json');
      final decoded = jsonDecode(raw) as Map<String, dynamic>;
      sections = (decoded['sections'] as List)
          .map((item) => Map<String, dynamic>.from(item as Map))
          .toList();
    }
    // A legacy backup can replace the catalog while the old upgrade marker
    // remains on the device. Verify actual IDs, not just the marker.
    final builtInProposalIds = {
      for (var n = 16; n <= 32; n++) 'section_${n.toString().padLeft(2, '0')}',
    };
    final presentIds = sections.map((s) => s['id'].toString()).toSet();
    final proposalChildren = {
      for (final section in sections)
        if (builtInProposalIds.contains(section['id']))
          for (final child in (section['children'] as List))
            (child as Map)['id'].toString(),
    };
    final expectedProposalChildren = {
      for (var n = 16; n <= 32; n++)
        for (var item = 1; item <= 8; item++)
          'section_${n.toString().padLeft(2, '0')}_item_${item.toString().padLeft(2, '0')}',
    };
    if (store.read(EnterpriseCatalogExpansion.markerKey) ==
            EnterpriseCatalogExpansion.version &&
        presentIds.containsAll(builtInProposalIds) &&
        proposalChildren.containsAll(expectedProposalChildren)) {
      return sections;
    }
    // Run once per existing installation, preserving the exact stored 134 IDs
    // and every local user modification. Fail closed on bad data.
    final errors = check(sections);
    if (errors.isNotEmpty) throw FormatException(errors.first);
    final rawExtension = await rootBundle
        .loadString('assets/data/enterprise_extension_catalog.json');
    final extension =
        (jsonDecode(rawExtension) as Map<String, dynamic>)['sections'] as List;
    final migrated = EnterpriseCatalogExpansion.merge(
        sections,
        extension
            .map((item) => Map<String, dynamic>.from(item as Map))
            .toList());
    final migrationIssues = check(migrated);
    if (migrationIssues.isNotEmpty) {
      throw FormatException(migrationIssues.first);
    }
    try {
      // Compare-and-set protects custom edits made between loading and the
      // migration write. Never replace a newer catalog silently.
      await store
          .writeRecordsBatch({key: migrated}, expectedRaw: {key: stored});
    } on StateError {
      if (store.read(key) != stored) return load();
      rethrow;
    }
    await store.write(EnterpriseCatalogExpansion.markerKey,
        EnterpriseCatalogExpansion.version);
    return migrated;
  }

  List<Map<String, dynamic>> _decode(String value) =>
      (jsonDecode(value) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  /// Safely validate a catalog imported from a portable backup.
  static List<String> check(List<Map<String, dynamic>> sections) {
    final errors = <String>[];
    final ids = <String>{};
    final globalChildIds = <String>{};
    for (final section in sections) {
      _checkVisual(section, errors);
      final id = section['id'];
      if (id is! String || id.isEmpty || !ids.add(id)) {
        errors.add('معرّف قسم رئيسي غير صالح أو مكرر');
      }
      if (section['title'] is! String ||
          (section['title'] as String).trim().isEmpty) {
        errors.add('عنوان قسم رئيسي مطلوب');
      }
      final rawChildren = section['children'];
      if (rawChildren is! List) {
        errors.add('قائمة الأقسام التعليمية غير صالحة');
        continue;
      }
      final childIds = <String>{};
      for (final child in rawChildren) {
        if (child is Map<String, dynamic>) _checkVisual(child, errors);
        if (child is! Map ||
            child['id'] is! String ||
            (child['id'] as String).isEmpty ||
            !childIds.add(child['id'] as String) ||
            !globalChildIds.add(child['id'] as String)) {
          errors.add('معرّف قسم فرعي غير صالح أو مكرر');
          continue;
        }
        if (child['title'] is! String ||
            (child['title'] as String).trim().isEmpty) {
          errors.add('عنوان قسم فرعي مطلوب');
        }
      }
    }
    return errors;
  }

  static void _checkVisual(Map<String, dynamic> item, List<String> errors) {
    for (final field in const ['color', 'secondaryColor']) {
      if (item[field] != null && SectionStyle.color(item[field]) == null) {
        errors.add('لون غير صالح: $field');
      }
    }
    for (final entry in const {
      'layout': SectionStyle.layouts,
      'density': SectionStyle.densities,
      'cardStyle': SectionStyle.cards,
      'headerStyle': SectionStyle.headers,
    }.entries) {
      if (item[entry.key] != null && !entry.value.contains(item[entry.key])) {
        errors.add('نمط قسم غير صالح: ${entry.key}');
      }
    }
    if (item['columns'] != null &&
        !SectionStyle.columns.contains(item['columns'])) {
      errors.add('عدد الأعمدة غير صالح');
    }
    for (final setting in <String, List<Object>>{
      'cornerRadius': SectionStyle.corners,
      'iconSize': SectionStyle.iconSizes,
      'cardPadding': SectionStyle.paddings,
      'textScale': SectionStyle.textScales,
    }.entries) {
      if (item[setting.key] != null &&
          !setting.value.contains(item[setting.key])) {
        errors.add('قيمة تصميم غير صالحة: ${setting.key}');
      }
    }
  }

  Future<void> saveIfUnchanged(
      List<Map<String, dynamic>> sections, String? expected) async {
    final issues = check(sections);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    await store.writeIfUnchanged(key, jsonEncode(sections),
        expectedRaw: expected);
  }

  Future<void> save(List<Map<String, dynamic>> sections) async {
    final issues = check(sections);
    if (issues.isNotEmpty) throw FormatException(issues.first);
    await store.write(key, jsonEncode(sections));
  }
}
