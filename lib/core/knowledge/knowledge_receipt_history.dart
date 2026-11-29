import 'knowledge_share_edit_receipt.dart';

/// Server-retained receipt metadata. No document payload is returned.
class KnowledgeReceiptHistory {
  const KnowledgeReceiptHistory(this.items, this.nextCursor, this.retained);
  final List<KnowledgeShareEditReceipt> items;
  final int? nextCursor;
  final int retained;
  factory KnowledgeReceiptHistory.parse(Object? raw, {int? before}) {
    if (raw is! Map ||
        raw['items'] is! List ||
        raw['currentRevision'] is! int ||
        raw['retained'] is! int) {
      throw const FormatException('Invalid receipt history');
    }
    final current = raw['currentRevision'] as int,
        retained = raw['retained'] as int,
        items = raw['items'] as List;
    if (current < 1 ||
        retained < 0 ||
        retained > 51 ||
        items.length > 10 ||
        items.length > retained) {
      throw const FormatException('Invalid receipt history size');
    }
    final result = <KnowledgeShareEditReceipt>[];
    for (final item in items) {
      if (item is! Map) throw const FormatException('Invalid receipt');
      final row = KnowledgeShareEditReceipt.parse(
          {...item, 'currentRevision': current});
      if (row.sequence < 1 ||
          (before != null && row.sequence >= before) ||
          (result.isNotEmpty && row.sequence != result.last.sequence - 1)) {
        throw const FormatException('Invalid receipt order');
      }
      result.add(row);
    }
    final cursor = raw['nextCursor'];
    if (cursor != null &&
        (cursor is! int ||
            result.length != 10 ||
            cursor != result.last.sequence)) {
      throw const FormatException('Invalid receipt cursor');
    }
    return KnowledgeReceiptHistory(
        List.unmodifiable(result), cursor as int?, retained);
  }
}
