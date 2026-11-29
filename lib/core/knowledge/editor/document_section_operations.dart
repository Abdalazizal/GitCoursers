import 'document_outline.dart';

class EditableDocumentSection {
  const EditableDocumentSection(this.id, this.title, this.text, this.offset);
  final int id, offset;
  final String title, text;
}

/// Partition only an unambiguous sequence of peer-level headings. Nested
/// headings stay with their section, and the preface is always preserved.
class DocumentSectionOperations {
  DocumentSectionOperations._(this.prefix, this.sections, this.separator);
  final String prefix, separator;
  final List<EditableDocumentSection> sections;
  factory DocumentSectionOperations.parse(String source, int level) {
    if (level < 1 || level > 6 || source.length > 300000) {
      throw const FormatException('حدود تنظيم المستند غير صالحة.');
    }
    if (source.contains('<!--') ||
        RegExp(r'^ {0,3}<', multiLine: true).hasMatch(source)) {
      throw const FormatException(
          'لا يمكن نقل أقسام Markdown مع كتل HTML غير محللة.');
    }
    final scan = DocumentOutline.scan(source);
    if (!scan.balanced) {
      throw const FormatException('أغلق الكود والمعادلات قبل نقل الأقسام.');
    }
    final headings = scan.headings.where((h) => h.level == level).toList();
    if (headings.isEmpty ||
        headings.length > 100 ||
        scan.headings
            .any((h) => h.offset > headings.first.offset && h.level < level)) {
      throw const FormatException('اختر مستوى عناوين متجانسًا (1–100 قسم).');
    }
    return DocumentSectionOperations._(
        source.substring(0, headings.first.offset),
        List.unmodifiable([
          for (var i = 0; i < headings.length; i++)
            EditableDocumentSection(
                i,
                headings[i].title,
                source.substring(
                    headings[i].offset,
                    i + 1 < headings.length
                        ? headings[i + 1].offset
                        : source.length),
                headings[i].offset)
        ]),
        source.contains('\r\n') ? '\r\n' : '\n');
  }

  /// IDs may repeat only if the user explicitly duplicated a section in the
  /// workspace. The UI previews the exact output before returning a draft.
  String compose(List<int> order, {required int limit}) {
    if (order.length > 100 ||
        order.any((id) => id < 0 || id >= sections.length)) {
      throw const FormatException('ترتيب الأقسام غير صالح.');
    }
    final out = StringBuffer(prefix);
    int size = prefix.length;
    for (var i = 0; i < order.length; i++) {
      final text = sections[order[i]].text;
      size += text.length;
      if (size > limit) {
        throw FormatException('النتيجة تتجاوز $limit وحدة نصية.');
      }
      out.write(text);
      if (i + 1 < order.length && !text.endsWith('\n')) {
        out.write(separator);
        size += separator.length;
      }
    }
    if (size > limit) throw FormatException('النتيجة تتجاوز $limit وحدة نصية.');
    return out.toString();
  }
}
