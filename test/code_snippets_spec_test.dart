import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/code_snippets.dart';

List<String> _texts(List<CodeToken> tokens, CodeTokenKind kind) => [
      for (final t in tokens)
        if (t.kind == kind) t.text
    ];

void main() {
  test(
      'the info string gives the language, the example marker and the lab reference',
      () {
    final doc = KnowledgeStudio.create(
        id: 'a',
        title: 'T',
        markdown: '```dart example lab=lab-7\nvoid main() {}\n```');
    final s = CodeSnippets.fromDocuments([doc]).single;
    expect(s.language, 'dart');
    expect(s.isExample, true);
    expect(s.labRef, 'lab-7');
  });

  test(
      'the Arabic example marker works, and a marker with no language reads as نص',
      () {
    final doc = KnowledgeStudio.create(
        id: 'a', title: 'T', markdown: '```مثال\nx = 1\n```');
    final s = CodeSnippets.fromDocuments([doc]).single;
    expect(s.isExample, true);
    expect(s.language, 'نص');
  });

  test('a lab reference is cut to 80 characters and an empty one is ignored',
      () {
    final long = KnowledgeStudio.create(
        id: 'a', title: 'T', markdown: '```lab=${'a' * 100}\nx\n```');
    expect(CodeSnippets.fromDocuments([long]).single.labRef!.length, 80);
    final empty = KnowledgeStudio.create(
        id: 'b', title: 'T', markdown: '```lab=\nx\n```');
    expect(CodeSnippets.fromDocuments([empty]).single.labRef, isNull);
  });

  test('language and examples-only filters narrow the list', () {
    final doc = KnowledgeStudio.create(
        id: 'a',
        title: 'T',
        markdown: '```dart\nA\n```\n\n```Python example\nB\n```');
    expect(
        CodeSnippets.fromDocuments([doc], language: 'python')
            .map((s) => s.content),
        ['B']);
    expect(
        CodeSnippets.fromDocuments([doc], examplesOnly: true)
            .map((s) => s.content),
        ['B']);
    expect(
        CodeSnippets.fromDocuments([doc], language: 'dart', examplesOnly: true),
        isEmpty);
  });

  test('search ignores Arabic diacritics and finds the lab reference', () {
    final doc = KnowledgeStudio.create(
        id: 'a', title: 'مُقتطف', markdown: '```dart lab=lab-7\nx\n```');
    expect(CodeSnippets.fromDocuments([doc], query: 'مقتطف').length, 1);
    expect(CodeSnippets.fromDocuments([doc], query: 'LAB-7').length, 1);
    expect(CodeSnippets.fromDocuments([doc], query: 'غير موجود'), isEmpty);
  });

  test(
      'blank and unclosed fences give no snippet, and ids follow the order in the document',
      () {
    final blank = KnowledgeStudio.create(
        id: 'b', title: 'T', markdown: '```dart\n   \n```');
    expect(CodeSnippets.fromDocuments([blank]), isEmpty);
    final open =
        KnowledgeStudio.create(id: 'o', title: 'T', markdown: '```dart\nx');
    expect(CodeSnippets.fromDocuments([open]), isEmpty);
    final two = KnowledgeStudio.create(
        id: 'a', title: 'T', markdown: '```\nfirst\n```\n\n```\nsecond\n```');
    expect(
        CodeSnippets.fromDocuments([two]).map((s) => s.id), ['a::0', 'a::1']);
  });

  test(
      'safe copy removes invisible characters and turns Windows line breaks into plain ones',
      () {
    final r = CodeSnippets.safeCopy('a​b\r\nc﻿');
    expect(r.text, 'ab\nc');
    expect(r.removed, 2);
    expect(CodeSnippets.safeCopy('plain').removed, 0);
  });

  test('dart code gets keyword, string and comment tokens', () {
    final t = CodeHighlight.tokenize('final x = "a"; // c', 'dart');
    expect(_texts(t, CodeTokenKind.keyword), ['final']);
    expect(_texts(t, CodeTokenKind.string), ['"a"']);
    expect(_texts(t, CodeTokenKind.comment), ['// c']);
    expect(t.map((e) => e.text).join(), 'final x = "a"; // c');
  });

  test('python uses # for comments and print is not a keyword', () {
    final t = CodeHighlight.tokenize('# hi\nprint(1)', 'python');
    expect(_texts(t, CodeTokenKind.comment), ['# hi']);
    expect(_texts(t, CodeTokenKind.number), ['1']);
    expect(_texts(t, CodeTokenKind.keyword), isEmpty);
  });

  test('sql keywords are recognised in any case and -- starts a comment', () {
    final t = CodeHighlight.tokenize('SELECT id FROM t -- note', 'sql');
    expect(_texts(t, CodeTokenKind.keyword), ['SELECT', 'FROM']);
    expect(_texts(t, CodeTokenKind.comment), ['-- note']);
  });

  test('block comments, decimals and let work in the JavaScript family', () {
    final t = CodeHighlight.tokenize('/* a */ let n = 2.5', 'ts');
    expect(_texts(t, CodeTokenKind.comment), ['/* a */']);
    expect(_texts(t, CodeTokenKind.keyword), ['let']);
    expect(_texts(t, CodeTokenKind.number), ['2.5']);
  });

  test(
      'an unknown language still colours strings and comments, and an open string stays plain',
      () {
    expect(CodeHighlight.family('unknown'), 'generic');
    final t = CodeHighlight.tokenize('a // b\n"abc', 'unknown');
    expect(_texts(t, CodeTokenKind.comment), ['// b']);
    expect(_texts(t, CodeTokenKind.string), isEmpty);
    expect(t.map((e) => e.text).join(), 'a // b\n"abc');
  });
}
