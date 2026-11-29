import '../knowledge_templates.dart';
import 'document_health.dart';

class TemplateQuality {
  const TemplateQuality(
      this.health, this.fields, this.repeatedFields, this.suspiciousMarkers);
  final DocumentHealth health;
  final List<String> fields;
  final int repeatedFields, suspiciousMarkers;
  factory TemplateQuality.inspect(String text) {
    final fields = KnowledgeTemplates.placeholders(text),
        counts = <String, int>{};
    final pattern = RegExp(r'\{\{([^{}\n]{1,60})\}\}');
    var suspect = 0;
    final stripped = text.replaceAllMapped(pattern, (m) {
      final name = m.group(1)!.trim();
      if (name.isEmpty) {
        suspect++;
      } else {
        counts[name] = (counts[name] ?? 0) + 1;
      }
      return '';
    });
    suspect += RegExp(r'\{\{|\}\}').allMatches(stripped).length;
    return TemplateQuality(
        DocumentHealth.inspect(text),
        List.unmodifiable(fields),
        counts.values.where((n) => n > 1).length,
        suspect);
  }
}
