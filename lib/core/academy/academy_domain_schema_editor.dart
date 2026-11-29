import 'dart:convert';

import 'academy_domain_extensions.dart';

/// Side-effect-free editing of the shared local field schema.
/// Never silently removes or reinterprets already stored domain values.
class AcademyDomainSchemaEditor {
  static List<Map<String, dynamic>> decode(String source) {
    final value = jsonDecode(source);
    if (value is! List) throw const FormatException('المخطط يجب أن يكون قائمة');
    final fields = <Map<String, dynamic>>[];
    for (final item in value) {
      if (item is! Map) throw const FormatException('تعريف حقل غير صالح');
      fields.add(Map<String, dynamic>.from(item));
    }
    final problems = AcademyDomainExtensions.schemaIssues(fields);
    if (problems.isNotEmpty) throw FormatException(problems.join('، '));
    return fields;
  }

  static String encode(List<Map<String, dynamic>> fields) =>
      const JsonEncoder.withIndent('  ').convert(fields);

  static List<String> impactIssues(
      List<Map<String, dynamic>> fields, List<Map<String, dynamic>> nodes) {
    final result = <String>[];
    for (final node in nodes.where((n) => n['type'] == 'field')) {
      final values = node['customFields'];
      if (values == null || (values is Map && values.isEmpty)) continue;
      if (values is! Map) {
        result.add('${node['id']}:invalid_custom_fields');
        continue;
      }
      final problems = AcademyDomainExtensions.valuesIssues(
          fields, Map<String, dynamic>.from(values));
      for (final problem in problems) {
        result.add('${node['id']}:$problem');
      }
    }
    return result;
  }

  static List<Map<String, dynamic>> upsert(
      List<Map<String, dynamic>> fields, Map<String, dynamic> candidate,
      {int? index}) {
    if (index != null && (index < 0 || index >= fields.length)) {
      throw RangeError.index(index, fields);
    }
    final next = [for (final field in fields) Map<String, dynamic>.from(field)];
    if (index == null) {
      next.add(Map<String, dynamic>.from(candidate));
    } else {
      next[index] = Map<String, dynamic>.from(candidate);
    }
    final errors = AcademyDomainExtensions.schemaIssues(next);
    if (errors.isNotEmpty) throw FormatException(errors.join('، '));
    return next;
  }

  static List<Map<String, dynamic>> remove(List<Map<String, dynamic>> fields,
      int index, List<Map<String, dynamic>> nodes) {
    if (index < 0 || index >= fields.length) {
      throw RangeError.index(index, fields);
    }
    final next = [
      for (var i = 0; i < fields.length; i++)
        if (i != index) Map<String, dynamic>.from(fields[i])
    ];
    final problems = impactIssues(next, nodes);
    if (problems.isNotEmpty) {
      throw FormatException(
          'الحقل مستخدم في بيانات المجالات: ${problems.take(5).join('، ')}');
    }
    return next;
  }

  static List<Map<String, dynamic>> move(
      List<Map<String, dynamic>> fields, int from, int to) {
    if (from < 0 || from >= fields.length) throw RangeError.index(from, fields);
    if (to < 0 || to >= fields.length) throw RangeError.index(to, fields);
    final next = [for (final field in fields) Map<String, dynamic>.from(field)];
    final item = next.removeAt(from);
    next.insert(to, item);
    return next;
  }
}
