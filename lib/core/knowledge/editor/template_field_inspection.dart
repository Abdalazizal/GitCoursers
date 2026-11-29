import '../knowledge_templates.dart';

class TemplateFieldInspection {
  static Map<String, int> occurrences(String source) {
    final names = KnowledgeTemplates.placeholders(source),
        result = <String, int>{for (final n in names) n: 0};
    for (final match in RegExp(r'\{\{([^{}\n]{1,60})\}\}').allMatches(source)) {
      final n = match.group(1)!.trim();
      if (result.containsKey(n)) result[n] = result[n]! + 1;
    }
    return result;
  }

  static ({String text, List<String> missing}) preview(
      String source, Map<String, String> values,
      {required int limit}) {
    final names = occurrences(source);
    if (values.keys.any((n) => !names.containsKey(n))) {
      throw const FormatException('حقل غير معروف');
    }
    final r = KnowledgeTemplates.fill(source, values);
    if (r.text.length > limit) {
      throw FormatException('المعاينة تتجاوز $limit حرفًا');
    }
    return r;
  }
}
