import '../knowledge_templates.dart';

/// Renames fields simultaneously in one pass: swaps are supported, accidental
/// merging with an untouched field is not. No mutation before validation.
abstract final class TemplateBulkFields {
  static final pattern = RegExp(r'\{\{([^{}\n]{1,60})\}\}');
  static Map<String, String> validate(
      String source, Map<String, String> changes) {
    final names = KnowledgeTemplates.placeholders(source).toSet();
    if (changes.length > 100 ||
        changes.keys.any((key) => !names.contains(key))) {
      throw const FormatException('حقول غير معروفة أو أكثر من 100 تعديل');
    }
    final normalized = <String, String>{};
    for (final entry in changes.entries) {
      final name = entry.value.trim();
      if (name.isEmpty ||
          name.length > 60 ||
          RegExp(r'[{}\r\n]').hasMatch(name)) {
        throw const FormatException('اسم حقل غير صالح');
      }
      normalized[entry.key] = name;
    }
    final resulting = names.map((n) => normalized[n] ?? n).toList();
    if (resulting.toSet().length != resulting.length) {
      throw const FormatException('تعارض أسماء الحقول؛ لن يتم دمج حقول مستقلة');
    }
    return normalized;
  }

  static String replacePart(String source, Map<String, String> validated) {
    return source.replaceAllMapped(pattern, (m) {
      final old = m.group(1)!.trim(), next = validated[old];
      return next == null || next == old ? m.group(0)! : '{{$next}}';
    });
  }

  static String rename(String source, Map<String, String> changes,
      {required int limit}) {
    final next = replacePart(source, validate(source, changes));
    if (next.length > limit) {
      throw FormatException('المحتوى يتجاوز $limit حرفًا');
    }
    return next;
  }
}
