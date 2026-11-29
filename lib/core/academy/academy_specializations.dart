import 'dart:convert';

/// Local-only specialization governance. Server authorization is separate.
class AcademySpecializations {
  static String normalizedTitle(Object? value) => (value?.toString() ?? '')
      .trim()
      .replaceAll(RegExp(r'\s+'), ' ')
      .toLowerCase();

  static List<String> validateMetadata(Map<String, dynamic> node) {
    if (node['type'] != 'discipline') return const [];
    final issues = <String>[];
    final code = node['specializationCode'];
    if (code != null &&
        (code is! String || !RegExp(r'^[A-Za-z0-9_-]{2,32}$').hasMatch(code))) {
      issues.add('رمز التخصص غير صالح: ${node['id']}');
    }
    final capacity = node['studentCapacity'];
    if (capacity != null &&
        (capacity is! int || capacity < 0 || capacity > 1000000)) {
      issues.add('السعة الطلابية غير صالحة: ${node['id']}');
    }
    final owner = node['academicOwner'];
    if (owner != null && (owner is! String || owner.length > 180)) {
      issues.add('المسؤول الأكاديمي غير صالح: ${node['id']}');
    }
    final outcomes = node['specializationOutcomes'];
    if (outcomes != null &&
        (outcomes is! List ||
            outcomes.length > 100 ||
            outcomes.any(
                (v) => v is! String || v.trim().isEmpty || v.length > 500))) {
      issues.add('مخرجات التخصص غير صالحة: ${node['id']}');
    }
    final keywords = node['specializationKeywords'];
    if (keywords != null &&
        (keywords is! List ||
            keywords.length > 30 ||
            keywords.any(
                (v) => v is! String || v.trim().isEmpty || v.length > 80))) {
      issues.add('الكلمات المفتاحية للتخصص غير صالحة: ${node['id']}');
    }
    final color = node['specializationColor'];
    if (color != null &&
        (color is! String || !RegExp(r'^#[0-9a-fA-F]{6}$').hasMatch(color))) {
      issues.add('لون هوية التخصص غير صالح: ${node['id']}');
    }
    final reviewAt = node['specializationReviewAt'];
    if (reviewAt != null &&
        (reviewAt is! String || DateTime.tryParse(reviewAt) == null)) {
      issues.add('موعد مراجعة التخصص غير صالح: ${node['id']}');
    }
    return issues;
  }

  /// Read-only audit; never changes curriculum records.
  static List<Map<String, dynamic>> audit(List<Map<String, dynamic>> nodes) {
    final fields = {
      for (final n in nodes.where((n) => n['type'] == 'field')) n['id']: n
    };
    final disciplines = nodes.where((n) => n['type'] == 'discipline').toList()
      ..sort((a, b) => '${a['id']}'.compareTo('${b['id']}'));
    final groups = <String, List<String>>{};
    final codes = <String, List<String>>{};
    for (final n in disciplines.where((n) => n['archived'] != true)) {
      final key = '${n['parentId']}|${normalizedTitle(n['title'])}';
      groups.putIfAbsent(key, () => []).add('${n['id']}');
      final code =
          (n['specializationCode'] ?? '').toString().trim().toLowerCase();
      if (code.isNotEmpty) codes.putIfAbsent(code, () => []).add('${n['id']}');
    }
    return disciplines.map((n) {
      final id = '${n['id']}';
      final parent = fields[n['parentId']];
      final issues = <String>[];
      if (parent == null) issues.add('missing_parent_field');
      if (parent?['archived'] == true && n['archived'] != true) {
        issues.add('active_under_archived_field');
      }
      if (groups['${n['parentId']}|${normalizedTitle(n['title'])}']?.length !=
              null &&
          groups['${n['parentId']}|${normalizedTitle(n['title'])}']!.length >
              1 &&
          n['archived'] != true) {
        issues.add('duplicate_title_in_field');
      }
      final code =
          (n['specializationCode'] ?? '').toString().trim().toLowerCase();
      if (code.isNotEmpty &&
          (codes[code]?.length ?? 0) > 1 &&
          n['archived'] != true) {
        issues.add('duplicate_specialization_code');
      }
      if (n['status'] == 'published' &&
          n['archived'] != true &&
          (n['academicOwner']?.toString().trim().isEmpty ?? true)) {
        issues.add('published_without_academic_owner');
      }
      issues.addAll(validateMetadata(n));
      final children = nodes
          .where((c) => c['parentId'] == n['id'] && c['type'] == 'track')
          .toList();
      if (n['archived'] == true && children.any((c) => c['archived'] != true)) {
        issues.add('archived_with_active_tracks');
      }
      return <String, dynamic>{
        'id': id,
        'title': n['title'],
        'fieldId': n['parentId'],
        'trackCount': children.length,
        'activeTracks': children.where((c) => c['archived'] != true).length,
        'issues': issues,
        'readyForReview': issues.isEmpty && n['archived'] != true,
      };
    }).toList();
  }

  static Map<String, dynamic> summary(List<Map<String, dynamic>> nodes) {
    final rows = audit(nodes);
    return {
      'schema': 'academy-specialization-audit-v1',
      'readOnly': true,
      'total': rows.length,
      'requiringAttention':
          rows.where((r) => (r['issues'] as List).isNotEmpty).length,
      'specializations': rows
    };
  }

  static String jsonExport(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert(summary(nodes));
}
