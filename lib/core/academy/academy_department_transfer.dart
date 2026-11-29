import 'dart:convert';

import 'academy_curriculum.dart';

/// Import/export department profiles as untrusted, draft-only local data.
/// Never restores a publication state or overwrites an existing catalog ID.
class AcademyDepartmentTransfer {
  static const format = 'shca-educational-departments-v1';
  static const maxImport = 100;
  static const profileKeys = [
    'id',
    'title',
    'fieldId',
    'description',
    'departmentCode',
    'academicOwner',
    'mission',
    'learningObjectives',
    'studentCapacity',
    'reviewCycleMonths',
    'language',
    'departmentColor',
    'departmentKeywords',
  ];

  static String exportJson(List<Map<String, dynamic>> nodes) =>
      const JsonEncoder.withIndent('  ').convert({
        'format': format,
        'scope': 'local_drafts_only',
        'departments': [
          for (final node in nodes.where((n) => n['type'] == 'department'))
            {
              for (final key in profileKeys)
                if (key == 'fieldId')
                  key: node['parentId']
                else if (node.containsKey(key))
                  key: node[key]
            }
        ],
      });

  static List<Map<String, dynamic>> prepare(String source,
      List<Map<String, dynamic>> existing, List<Map<String, dynamic>> links,
      {DateTime? now}) {
    if (utf8.encode(source).length > 1024 * 1024) {
      throw const FormatException('ملف الأقسام يتجاوز 1MB');
    }
    final data = jsonDecode(source);
    if (data is! Map ||
        data['format'] != format ||
        data['scope'] != 'local_drafts_only' ||
        data['departments'] is! List ||
        data.keys.any(
            (key) => !const ['format', 'scope', 'departments'].contains(key))) {
      throw const FormatException('صيغة استيراد الأقسام غير مدعومة');
    }
    final records = data['departments'] as List;
    if (records.isEmpty || records.length > maxImport) {
      throw const FormatException(
          'عدد الأقسام المستوردة يجب أن يكون من 1 إلى 100');
    }
    final ids = {for (final row in existing) row['id']};
    final drafts = <Map<String, dynamic>>[];
    final stamp = now ?? DateTime.now();
    for (final raw in records) {
      if (raw is! Map ||
          raw.keys.any((key) => !profileKeys.contains(key)) ||
          (raw.containsKey('description') && raw['description'] is! String)) {
        throw const FormatException('حقول قسم غير معروفة أو غير صالحة');
      }
      final id = raw['id'], title = raw['title'], fieldId = raw['fieldId'];
      if (id is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(id) ||
          !ids.add(id) ||
          title is! String ||
          title.trim().isEmpty ||
          fieldId is! String ||
          !RegExp(r'^[A-Za-z0-9_-]{1,120}$').hasMatch(fieldId)) {
        throw FormatException('معرّف قسم مكرر أو حقول هوية غير صالحة: $id');
      }
      drafts.add({
        ...AcademyCurriculum.create(
            id: id,
            type: 'department',
            title: title,
            parentId: fieldId,
            description: raw['description'] is String
                ? raw['description'] as String
                : '',
            now: stamp),
        for (final key in profileKeys)
          if (key != 'id' &&
              key != 'title' &&
              key != 'fieldId' &&
              key != 'description' &&
              raw.containsKey(key))
            key: raw[key],
        // Untrusted JSON never imports a publication status or audit marker.
        'status': 'draft', 'archived': false,
      });
    }
    final problems =
        AcademyCurriculum.validateAll([...existing, ...drafts], links);
    if (problems.isNotEmpty) throw FormatException(problems.first);
    return drafts;
  }
}
