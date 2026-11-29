import 'document_outline.dart';

class TemplateSection {
  const TemplateSection(this.index, this.title, this.text);
  final int index;
  final String title, text;
}

class TemplateSections {
  TemplateSections._(this.source, this.prefix, this.sections);
  final String source, prefix;
  final List<TemplateSection> sections;
  factory TemplateSections.parse(String source) {
    if (source.contains('<!--') ||
        RegExp(r'^ {0,3}<', multiLine: true).hasMatch(source)) {
      throw const FormatException('ترتيب الأقسام يدعم Markdown دون كتل HTML');
    }
    if (source.length > 20000) {
      throw const FormatException('يتجاوز القالب حد التحرير');
    }
    final scan = DocumentOutline.scan(source);
    if (!scan.balanced) {
      throw const FormatException(
          'أغلق كتل الكود والمعادلات قبل ترتيب الأقسام');
    }
    final headings = scan.headings.where((h) => h.level == 2).toList();
    if (headings.length < 2 ||
        headings.length > 50 ||
        scan.headings
            .any((h) => h.level == 1 && h.offset > headings.first.offset)) {
      throw const FormatException(
          'يلزم من 2 إلى 50 عنوانًا ## ضمن عنوان رئيسي واحد');
    }
    final sections = <TemplateSection>[];
    for (var i = 0; i < headings.length; i++) {
      final h = headings[i],
          end =
              i + 1 < headings.length ? headings[i + 1].offset : source.length;
      sections
          .add(TemplateSection(i, h.title, source.substring(h.offset, end)));
    }
    return TemplateSections._(
        source,
        source.substring(0, headings.first.offset),
        List.unmodifiable(sections));
  }
  String reorder(List<int> order, {required int limit}) {
    if (order.length != sections.length ||
        order.toSet().length != sections.length ||
        order.any((i) => i < 0 || i >= sections.length)) {
      throw const FormatException('ترتيب غير صالح');
    }
    if (List.generate(sections.length, (i) => i)
        .asMap()
        .entries
        .every((e) => order[e.key] == e.value)) {
      if (source.length > limit) {
        throw FormatException('المحتوى يتجاوز $limit حرفًا');
      }
      return source;
    }
    final out = StringBuffer(prefix),
        separator = source.contains('\r\n') ? '\r\n' : '\n';
    for (var i = 0; i < order.length; i++) {
      final text = sections[order[i]].text;
      out.write(text);
      if (i + 1 < order.length && !text.endsWith('\n')) out.write(separator);
    }
    final result = out.toString();
    if (result.length > limit) {
      throw FormatException('المحتوى يتجاوز $limit حرفًا');
    }
    return result;
  }
}
