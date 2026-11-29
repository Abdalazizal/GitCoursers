import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/published_book_content.dart';
import 'package:smart_horizons_academy/core/content/book_layout.dart';
import 'package:smart_horizons_academy/core/home/home_resume.dart';

void main() {
  test('structured book chapters are kept in exact order', () {
    final rows = PublishedBookContent.read({
      'title': 'كتاب',
      'chapters': [
        {'heading': 'الأول', 'body': 'نص أول'},
        {'heading': 'الثاني', 'body': 'نص ثان'},
      ],
    });
    expect(rows.length, 2);
    expect(rows.first.heading, 'الأول');
    expect(rows.last.body, 'نص ثان');
  });

  test('old books skip the generated cover and table of contents', () {
    const chapters = [
      BookChapter(heading: 'الدرس الأول', body: 'نص أول'),
      BookChapter(heading: 'الدرس الثاني', body: 'نص ثان'),
    ];
    final text = BookLayout.compose(chapters, title: 'كتاب', author: 'مؤلف');
    final rows = PublishedBookContent.read({
      'title': 'كتاب',
      'field1': text,
      'processingMethod': 'local_book_publishing_v3_10',
    });
    expect(
        rows.map((e) => e.heading).toList(), ['الدرس الأول', 'الدرس الثاني']);
  });

  test('bookmarks preserve chapter number, not a fabricated PDF page', () {
    final mark = HomeResume.upsert([],
        kind: 'book',
        contentId: 'book-1',
        title: 'كتاب',
        position: 2,
        total: 3,
        now: DateTime.utc(2026, 11, 13));
    expect(HomeResume.validate(mark), isEmpty);
    expect(mark.single['position'], 2);
  });
}
