import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_search.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_outline.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_statistics.dart';

void main() {
  test('literal Arabic offsets and non-overlap', () {
    expect(DocumentSearch.offsets('درس درس', 'درس'), [0, 4]);
    expect(DocumentSearch.offsets('aaaa', 'aa'), [0, 2]);
    expect(DocumentSearch.offsets('a.b', '.'), [1]);
  });
  test('replacement preserves literal input and rejects overflow', () {
    expect(DocumentSearch.replaceAll('x x', 'x', r'$1', limit: 8), r'$1 $1');
    expect(() => DocumentSearch.replaceAll('xx', 'x', 'aaaa', limit: 3),
        throwsFormatException);
    expect(() => DocumentSearch.replaceAll('xx', '', 'a', limit: 8),
        throwsFormatException);
  });
  test('headings ignore fenced code and formulas', () {
    final text = '# أول\n```\n# مخفي\n```\n\$\$\n# مخفي\n\$\$\n## ثاني';
    final h = DocumentOutline.parse(text);
    expect(h.map((x) => x.title), ['أول', 'ثاني']);
    expect(h.last.offset, text.indexOf('## ثاني'));
  });
  test('statistics distinguish UTF-8 bytes and Unicode scalars', () {
    final s = DocumentStatistics.fromText('أ ب\n😀');
    expect(s.words, 3);
    expect(s.characters, 5);
    expect(s.bytes, 10);
    expect(s.lines, 2);
  });
}
