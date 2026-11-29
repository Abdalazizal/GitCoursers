import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/code_snippets.dart';

List<String> keywordsOf(String code, String language) => [
      for (final t in CodeHighlight.tokenize(code, language))
        if (t.kind == CodeTokenKind.keyword) t.text,
    ];

void main() {
  test('new language names map to their families, case-insensitively', () {
    expect(CodeHighlight.family('Java'), 'java');
    expect(CodeHighlight.family('C++'), 'c');
    expect(CodeHighlight.family('cpp'), 'c');
    expect(CodeHighlight.family('Bash'), 'bash');
    expect(CodeHighlight.family('sh'), 'bash');
    expect(CodeHighlight.family('JSON'), 'json');
    expect(CodeHighlight.family('cobol'), 'generic');
  });

  test('Java highlights its keywords and leaves identifiers plain', () {
    expect(keywordsOf('public int count = 1;', 'java'), ['public', 'int']);
  });

  test('C highlights keywords, and // starts a comment', () {
    expect(keywordsOf('int x = 1; // return', 'c'), ['int']);
    final comments = [
      for (final t in CodeHighlight.tokenize('x // note', 'c'))
        if (t.kind == CodeTokenKind.comment) t.text
    ];
    expect(comments, ['// note']);
  });

  test('Bash uses # for comments and keeps its keywords', () {
    final tokens =
        CodeHighlight.tokenize('if true; then echo hi # note', 'bash');
    expect(keywordsOf('if true; then echo hi # note', 'bash'), ['if', 'then']);
    expect(
        tokens
            .where((t) => t.kind == CodeTokenKind.comment)
            .map((t) => t.text)
            .toList(),
        ['# note']);
  });

  test('JSON colours its strings and its literals', () {
    final tokens = CodeHighlight.tokenize('{"ok": true, "n": null}', 'json');
    expect(
        tokens
            .where((t) => t.kind == CodeTokenKind.string)
            .map((t) => t.text)
            .toList(),
        ['"ok"', '"n"']);
    expect(keywordsOf('{"ok": true, "n": null}', 'json'), ['true', 'null']);
  });

  test('highlighting still gives back the code exactly for every new family',
      () {
    for (final lang in ['java', 'c', 'bash', 'json']) {
      const code = 'if (x) { return "a#b"; } // done # x';
      final joined =
          CodeHighlight.tokenize(code, lang).map((t) => t.text).join();
      expect(joined, code);
    }
  });

  test('C#, Kotlin, HTML, and CSS names map to their families', () {
    expect(CodeHighlight.family('C#'), 'csharp');
    expect(CodeHighlight.family('KT'), 'kotlin');
    expect(CodeHighlight.family('HTML'), 'html');
    expect(CodeHighlight.family('css'), 'css');
  });

  test('C# and Kotlin keywords are highlighted and // still starts a comment',
      () {
    expect(keywordsOf('public static void Main()', 'csharp'),
        ['public', 'static', 'void']);
    expect(keywordsOf('fun main() { val x = 1 }', 'kotlin'), ['fun', 'val']);
    final comments = [
      for (final t in CodeHighlight.tokenize('val x // note', 'kotlin'))
        if (t.kind == CodeTokenKind.comment) t.text
    ];
    expect(comments, ['// note']);
  });

  test(
      'HTML highlights tag and attribute names; a URL is not read as a comment',
      () {
    expect(keywordsOf('<div class="a">', 'html'), ['div', 'class']);
    final comments = [
      for (final t in CodeHighlight.tokenize(
          '<a href="https://x.io">see https://x.io</a>', 'html'))
        if (t.kind == CodeTokenKind.comment) t.text
    ];
    expect(comments, isEmpty);
  });

  test(
      'CSS highlights the listed property names and leaves a URL with // alone',
      () {
    expect(keywordsOf('color: red; display: flex;', 'css'),
        ['color', 'display', 'flex']);
    final tokens = CodeHighlight.tokenize('background: url(http://a.b)', 'css');
    expect(tokens.where((t) => t.kind == CodeTokenKind.comment), isEmpty);
  });

  test('the new families give back the code exactly', () {
    for (final lang in ['csharp', 'kotlin', 'html', 'css']) {
      const code = 'x { return "a//b"; } /* c */ // done';
      expect(
          CodeHighlight.tokenize(code, lang).map((t) => t.text).join(), code);
    }
  });

  test('Go, Rust, Swift, PHP, and Ruby names map to their families', () {
    expect(CodeHighlight.family('Golang'), 'go');
    expect(CodeHighlight.family('RS'), 'rust');
    expect(CodeHighlight.family('Swift'), 'swift');
    expect(CodeHighlight.family('php'), 'php');
    expect(CodeHighlight.family('RB'), 'ruby');
  });

  test('keywords of the five new families are highlighted', () {
    expect(keywordsOf('func main() { return nil }', 'go'),
        ['func', 'return', 'nil']);
    expect(keywordsOf('fn main() { let mut x = 1; }', 'rust'),
        ['fn', 'let', 'mut']);
    expect(keywordsOf('guard let x = y else { return }', 'swift'),
        ['guard', 'let', 'else', 'return']);
    expect(keywordsOf(r'$a = array(1); echo $a;', 'php'), ['array', 'echo']);
    expect(keywordsOf('def hi; puts 1; end', 'ruby'), ['def', 'end']);
  });

  test('Ruby reads # as a comment, and Go reads // as a comment', () {
    final ruby = [
      for (final t in CodeHighlight.tokenize('x = 1 # note', 'ruby'))
        if (t.kind == CodeTokenKind.comment) t.text
    ];
    expect(ruby, ['# note']);
    final go = [
      for (final t in CodeHighlight.tokenize('x := 1 // note', 'go'))
        if (t.kind == CodeTokenKind.comment) t.text
    ];
    expect(go, ['// note']);
  });
}
