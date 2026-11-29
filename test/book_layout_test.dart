import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/book_layout.dart';

void main() {
  test('parses Arabic chapters and preserves paragraphs', () {
    final chapters =
        BookLayout.parse('# عنوان\nمقدمة الكتاب\n## الفصل الأول\nنص الدرس');
    expect(chapters.length, 2);
    expect(chapters[0].body, contains('مقدمة الكتاب'));
    expect(chapters[1].heading, 'الفصل الأول');
    expect(chapters[1].body, contains('نص الدرس'));
  });
  test('composes a table of contents without losing content', () {
    final output = BookLayout.compose(
        const [BookChapter(heading: 'المقدمة', body: 'نص أصلي')],
        title: 'كتابي');
    expect(output, contains('## الفهرس'));
    expect(output, contains('نص أصلي'));
  });
}
