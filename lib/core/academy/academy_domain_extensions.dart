import 'dart:convert';

/// Deterministic local domain tools. No write, publish or authorization side effects.
class AcademyDomainExtensions {
  static const fieldTypes = {'text', 'number', 'boolean', 'date', 'choice'};
  static const lifecycle = {'draft', 'in_review', 'approved', 'published'};

  /// Schema: [{key,label,type,required,options?,min?,max?}].
  static List<String> schemaIssues(List<dynamic> schema) {
    final issues = <String>[];
    final keys = <String>{};
    if (schema.length > 50) issues.add('too_many_fields');
    for (var i = 0; i < schema.length; i++) {
      final raw = schema[i];
      if (raw is! Map) {
        issues.add('field_${i}_invalid');
        continue;
      }
      final key = raw['key'];
      if (key is! String || !RegExp(r'^[a-z][a-z0-9_]{0,63}$').hasMatch(key)) {
        issues.add('field_${i}_invalid_key');
      } else if (!keys.add(key)) {
        issues.add('field_${i}_duplicate_key');
      }
      final label = raw['label'];
      if (label is! String || label.trim().isEmpty || label.length > 120) {
        issues.add('field_${i}_invalid_label');
      }
      final type = raw['type'];
      if (!fieldTypes.contains(type)) issues.add('field_${i}_invalid_type');
      if (raw['required'] != null && raw['required'] is! bool) {
        issues.add('field_${i}_invalid_required');
      }
      final min = raw['min'];
      final max = raw['max'];
      if ((min != null && min is! num) ||
          (max != null && max is! num) ||
          (min is num && max is num && min > max)) {
        issues.add('field_${i}_invalid_range');
      }
      if (type == 'choice') {
        final options = raw['options'];
        if (options is! List ||
            options.isEmpty ||
            options.length > 100 ||
            options.any((v) => v is! String || v.trim().isEmpty) ||
            options.toSet().length != options.length) {
          issues.add('field_${i}_invalid_options');
        }
      }
    }
    return issues;
  }

  static List<String> valuesIssues(
      List<dynamic> schema, Map<String, dynamic> values) {
    final issues = schemaIssues(schema);
    if (issues.isNotEmpty) return issues;
    final known = <String>{};
    for (final field in schema.cast<Map>()) {
      final key = field['key'] as String;
      known.add(key);
      final value = values[key];
      if (value == null || value == '') {
        if (field['required'] == true) issues.add('$key:required');
        continue;
      }
      final type = field['type'];
      var valid = true;
      if (type == 'text') valid = value is String;
      if (type == 'number') valid = value is num && value.isFinite;
      if (type == 'boolean') valid = value is bool;
      if (type == 'date') {
        valid = value is String &&
            RegExp(r'^\d{4}-\d{2}-\d{2}$').hasMatch(value) &&
            DateTime.tryParse(value) != null &&
            DateTime.tryParse(value)!.toIso8601String().startsWith(value);
      }
      if (type == 'choice') valid = field['options'].contains(value);
      if (!valid) {
        issues.add('$key:invalid_type_or_value');
        continue;
      }
      final size = type == 'text'
          ? (value as String).length
          : type == 'number'
              ? (value as num).toDouble()
              : null;
      if (size != null && field['min'] is num && size < field['min']) {
        issues.add('$key:below_min');
      }
      if (size != null && field['max'] is num && size > field['max']) {
        issues.add('$key:above_max');
      }
    }
    for (final key in values.keys) {
      if (!known.contains(key)) issues.add('$key:unknown_field');
    }
    return issues;
  }

  /// ISO 8601 timestamps must contain a timezone; ambiguous local times are rejected.
  static List<String> scheduleIssues(Map<String, dynamic> domain) {
    final issues = <String>[];
    final start = domain['visibleFrom'];
    final end = domain['visibleUntil'];
    DateTime? parse(Object? value, String key) {
      if (value == null) return null;
      if (value is! String ||
          !RegExp(r'(Z|[+-]\d{2}:\d{2})$').hasMatch(value)) {
        issues.add('${key}_timezone_required');
        return null;
      }
      final parsed = DateTime.tryParse(value);
      if (parsed == null) issues.add('${key}_invalid');
      return parsed;
    }

    final from = parse(start, 'visibleFrom');
    final until = parse(end, 'visibleUntil');
    if (from != null && until != null && !from.isBefore(until)) {
      issues.add('invalid_visibility_window');
    }
    return issues;
  }

  static bool visibleAt(Map<String, dynamic> domain, DateTime instant) {
    if (domain['archived'] == true ||
        domain['status'] != 'published' ||
        scheduleIssues(domain).isNotEmpty) {
      return false;
    }
    final from = domain['visibleFrom'];
    final until = domain['visibleUntil'];
    final t = instant.toUtc();
    if (from is String && t.isBefore(DateTime.parse(from).toUtc())) {
      return false;
    }
    if (until is String && !t.isBefore(DateTime.parse(until).toUtc())) {
      return false;
    }
    return true;
  }

  /// Import preview never mutates the current catalog. Supports JSON object with domains array.
  static Map<String, dynamic> importPreview(
      String jsonText, List<Map<String, dynamic>> existing) {
    dynamic decoded;
    try {
      decoded = jsonDecode(jsonText);
    } catch (_) {
      return {
        'readOnly': true,
        'accepted': <Map<String, dynamic>>[],
        'rejected': [
          {'reason': 'invalid_json'}
        ]
      };
    }
    if (decoded is! Map || decoded['domains'] is! List) {
      return {
        'readOnly': true,
        'accepted': <Map<String, dynamic>>[],
        'rejected': [
          {'reason': 'invalid_envelope'}
        ]
      };
    }
    final items = decoded['domains'] as List;
    if (items.length > 1000) {
      return {
        'readOnly': true,
        'accepted': <Map<String, dynamic>>[],
        'rejected': [
          {'reason': 'batch_too_large'}
        ]
      };
    }
    final ids = existing.map((e) => e['id']?.toString()).toSet();
    final accepted = <Map<String, dynamic>>[];
    final rejected = <Map<String, dynamic>>[];
    for (var i = 0; i < items.length; i++) {
      final raw = items[i];
      if (raw is! Map) {
        rejected.add({'index': i, 'reason': 'invalid_row'});
        continue;
      }
      final row = Map<String, dynamic>.from(raw);
      final id = row['id'];
      final title = row['title'];
      if (id is! String ||
          !RegExp(r'^[a-zA-Z0-9_-]{1,64}$').hasMatch(id) ||
          title is! String ||
          title.trim().isEmpty ||
          title.length > 160 ||
          row['type'] != 'field' ||
          (row['status'] != null && !lifecycle.contains(row['status']))) {
        rejected.add({'index': i, 'reason': 'invalid_domain'});
        continue;
      }
      if (!ids.add(id)) {
        rejected.add({'index': i, 'reason': 'duplicate_id'});
        continue;
      }
      accepted.add(row);
    }
    return {'readOnly': true, 'accepted': accepted, 'rejected': rejected};
  }
}
