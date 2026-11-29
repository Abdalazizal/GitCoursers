import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/markdown_edit.dart';

void main() {
  test('wrapping a selection keeps it selected inside the markers', () {
    final r = MarkdownEdit.wrap('abc', 0, 3, before: '**', after: '**');
    expect(r.text, '**abc**');
    expect(r.start, 2);
    expect(r.end, 5);
  });

  test('wrapping with no selection inserts and selects the placeholder', () {
    final r = MarkdownEdit.wrap('abc', 1, 1,
        before: '**', after: '**', placeholder: 'x');
    expect(r.text, 'a**x**bc');
    expect(r.start, 3);
    expect(r.end, 4);
  });

  test(
      'an out-of-range or reversed selection is treated as the end of the text',
      () {
    final outside = MarkdownEdit.wrap('abc', 5, 9, before: '**', after: '**');
    expect(outside.text, 'abc****');
    expect(outside.start, 5);
    final reversed = MarkdownEdit.wrap('abc', 2, 1, before: '[', after: ']');
    expect(reversed.text, 'abc[]');
  });

  test('a block after text without a line break starts on a new line', () {
    final r = MarkdownEdit.block('abc', 3, 3, '## h');
    expect(r.text, 'abc\n## h\n');
    expect(r.start, 4);
    expect(r.end, 8);
  });

  test(
      'a block at the start of the text or after a line break needs no extra break',
      () {
    expect(MarkdownEdit.block('', 0, 0, 'x').text, 'x\n');
    final afterBreak = MarkdownEdit.block('a\n', 2, 2, 'y');
    expect(afterBreak.text, 'a\ny\n');
    expect(afterBreak.start, 2);
    expect(afterBreak.end, 3);
  });

  test('an edit that would pass the 100000 character limit is refused', () {
    expect(() => MarkdownEdit.wrap('a' * 100000, 0, 0, before: 'b', after: ''),
        throwsFormatException);
    expect(
        MarkdownEdit.wrap('a' * 99999, 0, 0, before: 'b', after: '')
            .text
            .length,
        100000);
  });

  test('toolbar actions apply the same rules', () {
    expect(MarkdownEdit.actions['bold']!.apply('x', 0, 1).text, '**x**');
    final heading = MarkdownEdit.actions['heading']!.apply('', 0, 0);
    expect(heading.text, '## عنوان\n');
    expect(heading.start, 0);
    expect(heading.end, 8);
  });
}
