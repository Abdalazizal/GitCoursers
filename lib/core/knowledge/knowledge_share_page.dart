/// Validated page of account-scoped cloud shares. An empty page can still have a cursor.
class KnowledgeSharePage {
  const KnowledgeSharePage(this.items, this.nextCursor);
  final List<Map<String, dynamic>> items;
  final String? nextCursor;
  factory KnowledgeSharePage.parse(dynamic raw) {
    if (raw is! Map ||
        raw['items'] is! List ||
        (raw['nextCursor'] != null && raw['nextCursor'] is! String)) {
      throw const FormatException('Invalid share page');
    }
    final rows = <Map<String, dynamic>>[];
    final ids = <String>{};
    for (final item in raw['items'] as List) {
      if (item is! Map ||
          item['id'] is! String ||
          !ids.add(item['id'] as String)) {
        throw const FormatException('Invalid share item');
      }
      rows.add(Map<String, dynamic>.from(item));
    }
    if (rows.length > 50) throw const FormatException('Invalid page size');
    return KnowledgeSharePage(
        List.unmodifiable(rows), raw['nextCursor'] as String?);
  }
}
