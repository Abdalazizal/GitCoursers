import 'document_table.dart';

class DocumentTableSpan {
  const DocumentTableSpan(this.start, this.end, this.table, this.newline);
  final int start, end;
  final DocumentTable table;
  final String newline;
  String replace(String source, DocumentTable next, {required int limit}) {
    final result =
        source.replaceRange(start, end, next.markdown(newline: newline));
    if (result.length > limit) {
      throw FormatException('المحتوى يتجاوز $limit حرفًا.');
    }
    return result;
  }
}

/// Edit only well-formed, rectangular, top-level pipe tables, outside fenced
/// code, formula and HTML. Unknown Markdown stays untouched in the source.
class DocumentTableIndex {
  static List<DocumentTableSpan> scan(String source) {
    if (source.length > 300000) {
      throw const FormatException('المستند أكبر من حد فحص الجداول.');
    }
    if (source.contains('<!--') ||
        RegExp(r'^ {0,3}<', multiLine: true).hasMatch(source)) {
      throw const FormatException(
          'تحرير الجداول غير متاح مع كتل HTML غير محللة.');
    }
    final lines = source.split('\n'), offsets = <int>[];
    var offset = 0;
    for (final l in lines) {
      offsets.add(offset);
      offset += l.length + 1;
    }
    String text(int i) => lines[i].endsWith('\r')
        ? lines[i].substring(0, lines[i].length - 1)
        : lines[i];
    bool candidate(String l) =>
        l.startsWith('|') && l.trimRight().endsWith('|');
    List<String>? cells(String l) {
      if (!candidate(l) || l.contains('\\') || l.contains('`')) return null;
      final trimmed = l.trimRight();
      if (trimmed.length < 2) return null;
      return trimmed
          .substring(1, trimmed.length - 1)
          .split('|')
          .map((v) => v.trim())
          .toList();
    }

    final fence = RegExp(r'^ {0,3}(`{3,}|~{3,})(.*)$'),
        separator = RegExp(r'^:?-{3,}:?$');
    final result = <DocumentTableSpan>[];
    String? delimiter;
    var formula = false;
    for (var i = 0; i < lines.length; i++) {
      final l = text(i), m = fence.firstMatch(l);
      if (delimiter != null) {
        if (m != null &&
            m.group(1)!.startsWith(delimiter) &&
            m.group(2)!.trim().isEmpty) {
          delimiter = null;
        }
        continue;
      }
      if (l.trim() == r'$$') {
        formula = !formula;
        continue;
      }
      if (formula) continue;
      if (m != null) {
        delimiter = m.group(1)!;
        continue;
      }
      if (!candidate(l)) continue;
      // Treat the complete contiguous pipe block as one unit; do not edit a
      // rectangular subset of a malformed or oversized table.
      final start = i;
      while (i + 1 < lines.length && text(i + 1).trimLeft().startsWith('|')) {
        i++;
      }
      if (i - start < 1 ||
          i - start > DocumentTable.maxBodyRows + 1 ||
          start > 0 && text(start - 1).trim().isNotEmpty) {
        continue;
      }
      final block = [for (var j = start; j <= i; j++) cells(text(j))];
      if (block.any((r) => r == null)) continue;
      final header = block.first!, seps = block[1]!;
      if (header.isEmpty ||
          header.length != seps.length ||
          !seps.every(separator.hasMatch)) {
        continue;
      }
      final alignment = seps
          .map((v) => v.startsWith(':')
              ? (v.endsWith(':') ? 'center' : 'left')
              : v.endsWith(':')
                  ? 'right'
                  : 'default')
          .toList();
      try {
        final table = DocumentTable.checked(
            [header, ...block.skip(2).map((r) => r!)], alignment);
        if (result.length >= 100) {
          throw const FormatException('أكثر من 100 جدول مدعوم؛ قسّم المستند.');
        }
        result.add(DocumentTableSpan(
            offsets[start],
            offsets[i] + text(i).length,
            table,
            lines[start].endsWith('\r') ? '\r\n' : '\n'));
      } on FormatException {
        if (result.length >= 100) rethrow;
      }
    }
    if (delimiter != null || formula) {
      throw const FormatException(
          'أغلق كتل الكود والمعادلات قبل تحرير الجداول.');
    }
    return List.unmodifiable(result);
  }

  static String append(String source, DocumentTable table,
      {required int limit}) {
    final newline = source.contains('\r\n') ? '\r\n' : '\n';
    final next = source.isEmpty
        ? table.markdown(newline: newline)
        : '$source$newline$newline${table.markdown(newline: newline)}';
    if (next.length > limit) {
      throw FormatException('المحتوى يتجاوز $limit حرفًا.');
    }
    return next;
  }
}
