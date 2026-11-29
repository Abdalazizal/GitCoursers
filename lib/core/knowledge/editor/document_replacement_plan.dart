import 'document_search.dart';

class DocumentReplacementHit {
  const DocumentReplacementHit(
      this.offset, this.line, this.before, this.match, this.after);
  final int offset, line;
  final String before, match, after;
}

/// Literal multi-selection replacement. All offsets refer to the same immutable
/// source snapshot; replacements cannot shift later offsets or match themselves.
class DocumentReplacementPlan {
  const DocumentReplacementPlan._(this.source, this.query, this.hits);
  static const maxMatches = 5000, maxQuery = 300, maxReplacement = 1000;
  final String source, query;
  final List<DocumentReplacementHit> hits;
  factory DocumentReplacementPlan.build(String source, String query) {
    if (source.length > 300000 || query.isEmpty || query.length > maxQuery) {
      throw const FormatException('حدود البحث غير صالحة.');
    }
    final offsets = DocumentSearch.offsets(source, query);
    if (offsets.length > maxMatches) {
      throw const FormatException('نتائج كثيرة جدًا؛ حدد عبارة بحث أطول.');
    }
    var cursor = 0, line = 1;
    final result = <DocumentReplacementHit>[];
    for (final offset in offsets) {
      while (cursor < offset) {
        if (source.codeUnitAt(cursor) == 10) line++;
        cursor++;
      }
      final start = (offset - 40).clamp(0, offset).toInt(),
          end = (offset + query.length + 40)
              .clamp(offset + query.length, source.length)
              .toInt();
      // Do not show half of a UTF-16 surrogate pair at snippet boundaries.
      final left =
              start > 0 && _low(source.codeUnitAt(start)) ? start - 1 : start,
          right = end < source.length &&
                  end > 0 &&
                  _high(source.codeUnitAt(end - 1))
              ? end + 1
              : end;
      result.add(DocumentReplacementHit(
          offset,
          line,
          source.substring(left, offset),
          query,
          source.substring(offset + query.length, right)));
    }
    return DocumentReplacementPlan._(source, query, List.unmodifiable(result));
  }
  static bool _high(int v) => v >= 0xd800 && v <= 0xdbff;
  static bool _low(int v) => v >= 0xdc00 && v <= 0xdfff;
  String apply(Set<int> selected, String replacement, {required int limit}) {
    if (selected.isEmpty ||
        replacement.length > maxReplacement ||
        limit < 0 ||
        source.length + selected.length * (replacement.length - query.length) >
            limit) {
      throw const FormatException('التحديد أو حجم النتيجة غير صالح.');
    }
    final allowed = hits.map((h) => h.offset).toSet();
    if (!allowed.containsAll(selected)) {
      throw const FormatException('تحديد قديم أو خارج نتائج البحث.');
    }
    final out = StringBuffer();
    var cursor = 0;
    for (final hit in hits) {
      if (!selected.contains(hit.offset)) continue;
      out.write(source.substring(cursor, hit.offset));
      out.write(replacement);
      cursor = hit.offset + query.length;
    }
    out.write(source.substring(cursor));
    return out.toString();
  }
}
