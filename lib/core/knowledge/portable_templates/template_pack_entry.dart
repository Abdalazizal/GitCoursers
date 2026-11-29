import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../knowledge_templates.dart';
import '../editor/template_field_rules.dart';

/// Content-only exchange: never exports account IDs, template IDs, audit logs,
/// timestamps or other private documents. Imported records are new local templates.
class TemplatePackEntry {
  const TemplatePackEntry._(this.title, this.markdown, this.description,
      this.priority, this.icon, this.color, this.fieldRules);
  static const keys = {
    'title',
    'markdown',
    'description',
    'priority',
    'icon',
    'color'
  };
  final String title, markdown, description, priority, icon, color;
  final List<TemplateFieldRule> fieldRules;
  factory TemplatePackEntry.parse(Object? raw, {bool allowRules = true}) {
    if (raw is! Map ||
        !keys.every(raw.containsKey) ||
        keys.any((k) => raw[k] is! String) ||
        raw.keys.any(
            (k) => !keys.contains(k) && !(allowRules && k == 'fieldRules')) ||
        raw.containsKey('fieldRules') && raw['fieldRules'] is! List) {
      throw const FormatException('بنية قالب غير صالحة');
    }
    final title = raw['title'] as String,
        markdown = raw['markdown'] as String,
        description = raw['description'] as String,
        priority = raw['priority'] as String,
        icon = raw['icon'] as String,
        color = raw['color'] as String;
    if (title.trim().isEmpty ||
        title.length > 120 ||
        title != title.trim() ||
        markdown.trim().isEmpty ||
        markdown.length > 20000 ||
        description.length > 350 ||
        description != description.trim() ||
        !KnowledgeTemplates.priorities.contains(priority) ||
        !KnowledgeTemplates.icons.contains(icon) ||
        !KnowledgeTemplates.colors.contains(color)) {
      throw const FormatException('حقول قالب خارج الحدود المسموحة');
    }
    return TemplatePackEntry._(title, markdown, description, priority, icon,
        color, TemplateFieldRules.read(raw['fieldRules'], markdown));
  }
  factory TemplatePackEntry.fromLocal(Map<String, dynamic> row) =>
      TemplatePackEntry.parse({
        'title': (row['title'] as String).trim(),
        'markdown': row['markdown'],
        'description': (row['description'] as String).trim(),
        'priority': row['priority'] ?? 'normal',
        'icon': row['icon'] ?? 'dashboard',
        'color': row['color'] ?? 'default',
        if (row.containsKey('fieldRules')) 'fieldRules': row['fieldRules']
      });
  Map<String, dynamic> toJson() => {
        'title': title,
        'markdown': markdown,
        'description': description,
        'priority': priority,
        'icon': icon,
        'color': color,
        if (fieldRules.isNotEmpty)
          'fieldRules': TemplateFieldRules.encode(fieldRules)
      };
  String get digest =>
      sha256.convert(utf8.encode(jsonEncode(toJson()))).toString();
}
