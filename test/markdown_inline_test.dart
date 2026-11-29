import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/markdown_preview.dart';

/// Compact form: text, then one letter per emphasis (b bold, i italic, c code).
List<String> shape(String text) => [
      for (final s in MarkdownPreview.inline(text))
        '${s.text}${s.bold ? '|b' : ''}${s.italic ? '|i' : ''}${s.code ? '|c' : ''}'
    ];

void main() {
  test('bold inside a sentence splits into plain, bold and plain', () {
    expect(shape('a **b** c'), ['a ', 'b|b', ' c']);
  });

  test('italic at word boundaries is recognised', () {
    expect(shape('x _y_ z'), ['x ', 'y|i', ' z']);
  });

  test('an underscore inside a word is not italics', () {
    expect(shape('snake_case_name'), ['snake_case_name']);
  });

  test('inline code keeps its text without the backticks', () {
    expect(shape('run `ls -la` now'), ['run ', 'ls -la|c', ' now']);
  });

  test('unmatched or empty markers stay as plain text', () {
    expect(shape('**unclosed'), ['**unclosed']);
    expect(shape('****'), ['****']);
    expect(shape('_ spaced _'), ['_ spaced _']);
  });

  test('empty text gives no spans', () {
    expect(MarkdownPreview.inline(''), isEmpty);
  });
}
