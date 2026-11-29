import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/content/book_restorer.dart';

void main() {
  test('organizes chapters and retains source without rewriting facts', () {
    const source =
        'الفصل الأول\nمعلومة علمية أصلية.\n\nالفصل الثاني\nنتيجة التجربة.';
    final result = BookRestorer.restore(title: 'العلوم', source: source);
    expect(result.chapters.length, 2);
    expect(result.markdown, contains('## الفصل الأول'));
    expect(result.markdown, contains('معلومة علمية أصلية.'));
    expect(result.original, source);
  });
  test('rejects empty source', () {
    expect(() => BookRestorer.restore(title: 'كتاب', source: '  '),
        throwsFormatException);
  });
  test('flags unstructured input for manual review', () {
    final result = BookRestorer.restore(title: 'كتاب', source: 'نص غير مقسم');
    expect(result.warnings, isNotEmpty);
  });
}
