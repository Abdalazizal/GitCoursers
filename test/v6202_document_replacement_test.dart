import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/document_replacement_plan.dart';

void main() {
  test('replace selected offsets without changing other matches or cascading',
      () {
    final p = DocumentReplacementPlan.build('a a\na a', 'a');
    expect(p.hits.map((h) => h.line), [1, 1, 2, 2]);
    expect(p.apply({0, 4}, 'aa', limit: 20), 'aa a\naa a');
  });
  test('invalid selection and size fail', () {
    final p = DocumentReplacementPlan.build('abc abc', 'abc');
    expect(() => p.apply({1}, 'x', limit: 20), throwsFormatException);
    expect(() => p.apply({0, 4}, '1234', limit: 8), throwsFormatException);
  });
  test('empty replacements delete only selected occurrence', () {
    final p = DocumentReplacementPlan.build('word word', 'word');
    expect(p.apply({5}, '', limit: 100), 'word ');
  });
  test('search is nonoverlapping and bounded', () {
    final p = DocumentReplacementPlan.build('aaaa', 'aa');
    expect(p.hits.map((h) => h.offset), [0, 2]);
    expect(() => DocumentReplacementPlan.build('a' * 5001, 'a'),
        throwsFormatException);
  });
  test('snippet avoids splitting UTF16 surrogate pair', () {
    final source = '😀${'a' * 39}x${'b' * 39}😀';
    final h = DocumentReplacementPlan.build(source, 'x').hits.single;
    expect(h.before.startsWith('😀'), true);
    expect(h.after.endsWith('😀'), true);
  });
}
