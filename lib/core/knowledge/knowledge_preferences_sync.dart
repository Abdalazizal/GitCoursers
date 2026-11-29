import 'dart:convert';
import 'knowledge_templates.dart';
import '../serialization/bounded_json.dart';

/// Strict local-side decode, using the same schema that the template editor uses.
class KnowledgePreferencesSnapshot {
  KnowledgePreferencesSnapshot(this.revision, this.templates, this.view);
  final int revision;
  final List<Map<String, dynamic>> templates;
  final String? view;
  factory KnowledgePreferencesSnapshot.parse(Object? raw) {
    if (raw is! Map ||
        raw['revision'] is! int ||
        (raw['revision'] as int) < 0) {
      throw const FormatException('Invalid preference revision');
    }
    final revision = raw['revision'] as int;
    if (revision == 0 && raw['payload'] == null) {
      return KnowledgePreferencesSnapshot(0, [], null);
    }
    if (revision == 0 || raw['payload'] is! String) {
      throw const FormatException('Invalid preference payload');
    }
    final value = BoundedJson.decode(raw['payload'] as String);
    if (value is! Map ||
        value['format'] != 'knowledge_preferences_v1' ||
        value['templates'] is! List ||
        (value['view'] != null && value['view'] is! String)) {
      throw const FormatException('Invalid preference format');
    }
    final rows = (value['templates'] as List)
        .map((e) => Map<String, dynamic>.from(e as Map))
        .toList();
    if (KnowledgeTemplates.validate(rows).isNotEmpty) {
      throw const FormatException('Invalid template data');
    }
    return KnowledgePreferencesSnapshot(
        revision, rows, value['view'] as String?);
  }
  static String encode(List<Map<String, dynamic>> templates, String? view) {
    if (KnowledgeTemplates.validate(templates).isNotEmpty) {
      throw const FormatException('Invalid local templates');
    }
    final result = jsonEncode({
      'format': 'knowledge_preferences_v1',
      'templates': templates,
      'view': view
    });
    if (utf8.encode(result).length > 500000) {
      throw const FormatException('Preference payload limit');
    }
    return result;
  }

  static Object? _canonical(Object? value) {
    if (value is List) return value.map(_canonical).toList();
    if (value is Map) {
      final keys = value.keys.cast<String>().toList()..sort();
      return {for (final key in keys) key: _canonical(value[key])};
    }
    return value;
  }

  static bool sameTemplate(
          Map<String, dynamic> left, Map<String, dynamic> right) =>
      jsonEncode(_canonical(left)) == jsonEncode(_canonical(right));

  /// Adds only missing rows. A conflicting ID prevents all local writes.
  List<Map<String, dynamic>> addTo(List<Map<String, dynamic>> local) {
    final result = [...local];
    final byId = {for (final row in local) row['id']: row};
    for (final row in templates) {
      final old = byId[row['id']];
      if (old == null) {
        result.add(row);
      } else if (!sameTemplate(old, row)) {
        throw const FormatException('Conflicting template');
      }
    }
    if (KnowledgeTemplates.validate(result).isNotEmpty) {
      throw const FormatException('Combined template limit');
    }
    return result;
  }
}
