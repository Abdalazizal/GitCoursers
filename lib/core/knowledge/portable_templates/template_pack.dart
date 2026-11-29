import 'dart:convert';
import 'package:crypto/crypto.dart';
import '../knowledge_templates.dart';
import '../editor/template_field_rules.dart';
import '../../serialization/bounded_json.dart';
import 'template_pack_entry.dart';

class TemplatePack {
  TemplatePack._(Iterable<TemplatePackEntry> entries)
      : entries = List.unmodifiable(entries);
  static const format = 'shca_knowledge_template_pack_v1',
      formatWithRules = 'shca_knowledge_template_pack_v2',
      formatWithConditions = 'shca_knowledge_template_pack_v3',
      formatWithGroups = 'shca_knowledge_template_pack_v4',
      formatWithVisibility = 'shca_knowledge_template_pack_v5',
      formatWithCascade = 'shca_knowledge_template_pack_v6',
      maxBytes = 500000;
  final List<TemplatePackEntry> entries;
  static String _digest(List<Map<String, dynamic>> rows) =>
      sha256.convert(utf8.encode(jsonEncode(rows))).toString();
  factory TemplatePack.fromLocal(List<Map<String, dynamic>> rows) {
    if (rows.isEmpty || KnowledgeTemplates.validate(rows).isNotEmpty) {
      throw const FormatException('اختر قوالب صالحة للتصدير');
    }
    final distinct = <String, TemplatePackEntry>{};
    for (final row in rows) {
      final item = TemplatePackEntry.fromLocal(row);
      distinct.putIfAbsent(item.digest, () => item);
    }
    final pack = TemplatePack._(distinct.values);
    pack.encode();
    return pack;
  }
  String encode() {
    final rows = entries.map((e) => e.toJson()).toList();
    if (rows.isEmpty || rows.length > KnowledgeTemplates.maxTemplates) {
      throw const FormatException('عدد القوالب غير صالح');
    }
    final out = jsonEncode({
      'format': _cascade(entries)
          ? formatWithCascade
          : _advanced(entries)
              ? formatWithVisibility
              : entries.any((e) => e.fieldRules
                      .any((r) => r.requiredWhen?.composite == true))
                  ? formatWithGroups
                  : entries.any((e) =>
                          e.fieldRules.any((r) => r.requiredWhen != null))
                      ? formatWithConditions
                      : entries.any((e) => e.fieldRules.isNotEmpty)
                          ? formatWithRules
                          : format,
      'templates': rows,
      'digest': _digest(rows)
    });
    if (utf8.encode(out).length > maxBytes) {
      throw const FormatException('حجم الحزمة أكبر من الحد؛ اختر مجموعة أصغر');
    }
    return out;
  }

  static bool _cascade(List<TemplatePackEntry> entries) =>
      entries.any((e) => TemplateFieldRules.hasCascade(e.fieldRules));
  static bool _advanced(List<TemplatePackEntry> entries) =>
      entries.any((e) => e.fieldRules
          .any((r) => r.visibleWhen != null || r.requiredWhen?.nested == true));
  factory TemplatePack.parse(List<int> bytes) {
    if (bytes.isEmpty || bytes.length > maxBytes) {
      throw const FormatException('حجم حزمة القوالب غير صالح');
    }
    final raw = BoundedJson.decode(utf8.decode(bytes), maxBytes: maxBytes);
    if (raw is! Map ||
        raw.length != 3 ||
        !raw.containsKey('format') ||
        !raw.containsKey('templates') ||
        !raw.containsKey('digest') ||
        !const [
          format,
          formatWithRules,
          formatWithConditions,
          formatWithGroups,
          formatWithVisibility,
          formatWithCascade
        ].contains(raw['format']) ||
        raw['templates'] is! List ||
        raw['digest'] is! String) {
      throw const FormatException('صيغة حزمة غير مدعومة');
    }
    final list = raw['templates'] as List;
    if (list.isEmpty || list.length > KnowledgeTemplates.maxTemplates) {
      throw const FormatException('عدد القوالب غير صالح');
    }
    final entries = list
        .map((row) =>
            TemplatePackEntry.parse(row, allowRules: raw['format'] != format))
        .toList(growable: false);
    if (raw['format'] != formatWithCascade && _cascade(entries)) {
      throw const FormatException(
          'التبعيات المتسلسلة تتطلب صيغة الحزمة السادسة.');
    }
    if (!const [formatWithVisibility, formatWithCascade]
            .contains(raw['format']) &&
        _advanced(entries)) {
      throw const FormatException(
          'الشروط المتداخلة والإظهار تتطلب صيغة الحزمة الخامسة.');
    }
    if (!const [formatWithGroups, formatWithVisibility, formatWithCascade]
            .contains(raw['format']) &&
        entries.any((e) =>
            e.fieldRules.any((r) => r.requiredWhen?.composite == true))) {
      throw const FormatException('مجموعات الشروط تتطلب صيغة الحزمة الرابعة.');
    }
    if (!const [
          formatWithConditions,
          formatWithGroups,
          formatWithVisibility,
          formatWithCascade
        ].contains(raw['format']) &&
        entries.any((e) => e.fieldRules.any((r) => r.requiredWhen != null))) {
      throw const FormatException('الشروط تتطلب صيغة الحزمة الثالثة.');
    }
    if (entries.map((e) => e.digest).toSet().length != entries.length ||
        _digest(entries.map((e) => e.toJson()).toList()) != raw['digest']) {
      throw const FormatException('بصمة الحزمة غير مطابقة أو بها تكرار');
    }
    return TemplatePack._(entries);
  }
}
