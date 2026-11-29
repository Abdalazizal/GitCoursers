import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/markdown_preview.dart';

List<String> kinds(List<MarkdownBlock> blocks) =>
    [for (final b in blocks) b.kind];

void main() {
  test('headings, paragraphs, lists and quotes are read in order', () {
    final blocks = MarkdownPreview.parse(
        '# عنوان\nنص أول\nنص ثان\n\n- نقطة\n1. خطوة\n> اقتباس');
    expect(
        kinds(blocks), ['heading', 'paragraph', 'bullet', 'numbered', 'quote']);
    expect(blocks[0].level, 1);
    expect(blocks[0].text, 'عنوان');
    expect(blocks[1].text, 'نص أول نص ثان');
    expect(blocks[2].text, 'نقطة');
    expect(blocks[3].text, '1. خطوة');
    expect(blocks[4].text, 'اقتباس');
  });

  test('a fenced code block keeps its blank lines and inner text', () {
    final blocks = MarkdownPreview.parse('```\nx = 1\n\ny\n```');
    expect(kinds(blocks), ['code']);
    expect(blocks.single.text, 'x = 1\n\ny');
  });

  test('an unclosed fence runs to the end of the text', () {
    final blocks = MarkdownPreview.parse('```\nunclosed');
    expect(kinds(blocks), ['code']);
    expect(blocks.single.text, 'unclosed');
  });

  test('a formula block and a table are read; the separator row is dropped',
      () {
    final formula = MarkdownPreview.parse('\$\$\nE=mc^2\n\$\$');
    expect(kinds(formula), ['formula']);
    expect(formula.single.text, 'E=mc^2');
    final table = MarkdownPreview.parse('| a | b |\n| --- | --- |\n| 1 | 2 |');
    expect(kinds(table), ['table']);
    expect(table.single.rows, [
      ['a', 'b'],
      ['1', '2']
    ]);
  });

  test('a rule, a seven-hash line and empty text are read as the spec requires',
      () {
    expect(kinds(MarkdownPreview.parse('---')), ['rule']);
    final seven = MarkdownPreview.parse('####### سبعة');
    expect(kinds(seven), ['paragraph']);
    expect(seven.single.text, '####### سبعة');
    expect(MarkdownPreview.parse(''), isEmpty);
  });

  test('windows line endings read the same as unix ones', () {
    final blocks = MarkdownPreview.parse('a\r\nb');
    expect(kinds(blocks), ['paragraph']);
    expect(blocks.single.text, 'a b');
  });
}
