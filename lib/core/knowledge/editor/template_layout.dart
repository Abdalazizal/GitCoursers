import '../knowledge_templates.dart';

/// Building blocks append to the original Markdown; the original remains intact.
class TemplateLayoutBlock {
  const TemplateLayoutBlock(this.id, this.title, this.markdown);
  final int id;
  final String title, markdown;
}

class TemplateLayout {
  static const blocks = <String, String>{
    'عنوان قسم': '## عنوان القسم\n\nمحتوى القسم',
    'أهداف': '## الأهداف\n\n- {{الهدف}}',
    'قائمة تحقق': '- [ ] المهمة الأولى\n- [ ] المهمة الثانية',
    'جدول مقارنة':
        '| المعيار | النتيجة |\n| --- | --- |\n| {{المعيار}} | {{النتيجة}} |',
    'ملاحظات': '## الملاحظات\n\n> {{ملاحظة}}',
    'أسئلة مراجعة': '## أسئلة للمراجعة\n\n1. {{السؤال}}',
    'كود': '```\n// الكود\n```',
    'مصادر': '## المصادر\n\n- {{المصدر}}',
    'فاصل': '---',
  };
  static String compose(String original, List<TemplateLayoutBlock> added,
      {required int limit}) {
    if (added.length > 40 ||
        added.map((b) => b.id).toSet().length != added.length ||
        added.any((b) => b.markdown.trim().isEmpty)) {
      throw const FormatException('ترتيب الأقسام غير صالح');
    }
    final result = added.isEmpty
        ? original
        : [if (original.isNotEmpty) original, ...added.map((b) => b.markdown)]
            .join('\n\n');
    if (result.length > limit) {
      throw FormatException('المحتوى يتجاوز $limit حرفًا');
    }
    return result;
  }

  static String rename(String source, String previous, String next,
      {required int limit}) {
    final name = next.trim();
    if (!KnowledgeTemplates.placeholders(source).contains(previous) ||
        name.isEmpty ||
        name.length > 60 ||
        RegExp(r'[{}\r\n]').hasMatch(name)) {
      throw const FormatException('اسم حقل غير صالح');
    }
    if (name != previous &&
        KnowledgeTemplates.placeholders(source).contains(name)) {
      throw const FormatException('يوجد حقل بهذا الاسم');
    }
    final updated = source.replaceAllMapped(RegExp(r'\{\{([^{}\n]{1,60})\}\}'),
        (m) => m.group(1)!.trim() == previous ? '{{$name}}' : m.group(0)!);
    if (updated.length > limit) {
      throw FormatException('المحتوى يتجاوز $limit حرفًا');
    }
    return updated;
  }
}
