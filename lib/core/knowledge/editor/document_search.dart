/// Literal, case-sensitive search; offsets match the Flutter editing controller.
class DocumentSearch {
  static List<int> offsets(String source, String query) {
    if (query.isEmpty) return const [];
    final result = <int>[];
    var from = 0;
    while (from <= source.length - query.length) {
      final index = source.indexOf(query, from);
      if (index < 0) break;
      result.add(index);
      from = index + query.length;
    }
    return result;
  }

  /// Replace exactly one of the current literal matches; reject a stale offset.
  static String replaceAt(
      String source, String query, String replacement, int offset,
      {required int limit}) {
    if (query.isEmpty || !offsets(source, query).contains(offset)) {
      throw const FormatException('موضع البحث غير صالح');
    }
    if (source.length - query.length + replacement.length > limit) {
      throw const FormatException('النتيجة تتجاوز حد المحتوى');
    }
    return source.replaceRange(offset, offset + query.length, replacement);
  }

  static String replaceAll(String source, String query, String replacement,
      {required int limit}) {
    if (query.isEmpty) throw const FormatException('نص البحث مطلوب');
    final count = offsets(source, query).length;
    if (source.length + count * (replacement.length - query.length) > limit) {
      throw const FormatException('النتيجة تتجاوز حد المحتوى');
    }
    return source.replaceAll(query, replacement);
  }
}
