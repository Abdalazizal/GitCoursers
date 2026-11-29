import 'book_layout.dart';

/// Backward-compatible extraction for books saved by the publishing studio.
/// New publications have structured chapters; legacy publications stored a
/// composed Markdown page containing a front page and table of contents.
class PublishedBookContent {
  static List<BookChapter> read(Map<String, dynamic> book) {
    final raw = book['chapters'];
    if (raw is List && raw.isNotEmpty) {
      final result = <BookChapter>[];
      for (final item in raw) {
        if (item is! Map ||
            item['heading'] is! String ||
            item['body'] is! String ||
            (item['heading'] as String).trim().isEmpty) {
          throw const FormatException('Invalid structured chapter');
        }
        result.add(BookChapter(
            heading: (item['heading'] as String).trim(),
            body: item['body'] as String));
      }
      return result;
    }
    final content = (book['field1'] ?? '').toString();
    final all = BookLayout.parse(content);
    if (book['processingMethod'] != 'local_book_publishing_v3_10') return all;
    final title = book['title']?.toString() ?? '';
    final chapters = [...all];
    if (chapters.isNotEmpty &&
        chapters.first.heading == title &&
        chapters.first.body.contains('قالب:')) {
      chapters.removeAt(0);
    }
    if (chapters.isNotEmpty && chapters.first.heading == 'الفهرس') {
      chapters.removeAt(0);
    }
    return chapters;
  }
}
