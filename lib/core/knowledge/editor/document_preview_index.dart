import '../markdown_preview.dart';
import '../../catalog/section_records.dart';

/// Search rendered blocks, including table cells, without modifying content.
class DocumentPreviewIndex {
  static List<int> find(List<MarkdownBlock> blocks, String query, String kind) {
    final needle = SectionRecords.normalized(query.trim());
    final result = <int>[];
    for (var i = 0; i < blocks.length; i++) {
      final b = blocks[i];
      if (kind != 'all' && b.kind != kind) continue;
      if (needle.isEmpty ||
          SectionRecords.normalized(b.text).contains(needle) ||
          b.rows.any((row) => row.any(
              (cell) => SectionRecords.normalized(cell).contains(needle)))) {
        result.add(i);
      }
    }
    return result;
  }
}
