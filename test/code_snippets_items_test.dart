import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/code_snippets.dart';
import 'package:smart_horizons_academy/core/knowledge/code_snippet_meta.dart';

void main() {
  test(
      'the hash is a fixed value: x is 120 (78 in hex), ab is 3105 (c21 in hex)',
      () {
    expect(CodeSnippets.hashOf('x'), '78');
    expect(CodeSnippets.hashOf('ab'), 'c21');
  });

  test(
      'a snippet key is the document id plus the content hash, and changes with the text',
      () {
    final doc =
        KnowledgeStudio.create(id: 'a', title: 'T', markdown: '```\nx\n```');
    final s = CodeSnippets.fromDocuments([doc]).single;
    expect(s.contentKey, 'a#78');
    final edited =
        KnowledgeStudio.create(id: 'a', title: 'T', markdown: '```\ny\n```');
    expect(CodeSnippets.fromDocuments([edited]).single.contentKey,
        isNot(s.contentKey));
  });

  test(
      'lab references map to workspace tabs, and unknown or missing ones map to null',
      () {
    expect(labTabFor('science'), 6);
    expect(labTabFor('editor'), 0);
    expect(labTabFor('nope'), isNull);
    expect(labTabFor(null), isNull);
  });

  test(
      'the focus filters keep known labs, snippets with a source, or snippets with no language',
      () {
    final doc = KnowledgeStudio.create(
        id: 'a',
        title: 'T',
        sourceRef: 'محاضرة 1',
        markdown:
            '```dart lab=science\nA\n```\n\n```lab=unknown\nB\n```\n\n```\nC\n```');
    expect(
        CodeSnippets.fromDocuments([doc], focus: 'lab').map((s) => s.content),
        ['A']);
    expect(CodeSnippets.fromDocuments([doc], focus: 'source').length, 3);
    expect(
        CodeSnippets.fromDocuments([doc], focus: 'unknown')
            .map((s) => s.content),
        ['B', 'C']);
  });

  test(
      'history lists the snippet at the same position in each revision, oldest first',
      () {
    final doc = <String, dynamic>{
      'id': 'a',
      'title': 'T',
      'version': 2,
      'markdown': '```\nnew\n```',
      'revisions': [
        {'version': 1, 'markdown': '```\nold\n```'}
      ]
    };
    final h = CodeSnippets.history(doc, 0);
    expect(h.map((e) => e.version).toList(), [1, 2]);
    expect(h.map((e) => e.content).toList(), ['old', 'new']);
    expect(CodeSnippets.history(doc, 5), isEmpty);
  });

  test(
      'a line diff lists lines that appeared and disappeared, and ignores blank lines',
      () {
    final d = CodeSnippets.lineDiff('a\nb\nc', 'a\nc\nd\n\n');
    expect(d.added, ['d']);
    expect(d.removed, ['b']);
  });

  test(
      'exported Markdown uses a fence longer than any backtick run in the code',
      () {
    final doc = KnowledgeStudio.create(
        id: 'a', title: 'T', markdown: '```dart\nx ``` y\n```');
    final out = CodeSnippets.exportMarkdown(CodeSnippets.fromDocuments([doc]));
    expect(out, contains('````dart\nx ``` y\n````'));
    expect(out, contains('## T'));
  });

  test('exported JSON holds each snippet with its fields', () {
    final doc = KnowledgeStudio.create(
        id: 'a', title: 'T', markdown: '```python example\np\n```');
    final decoded =
        jsonDecode(CodeSnippets.exportJson(CodeSnippets.fromDocuments([doc])))
            as List;
    final first = decoded.single as Map;
    expect(first['title'], 'T');
    expect(first['language'], 'python');
    expect(first['isExample'], true);
    expect(first['content'], 'p');
  });

  test(
      'metrics count examples, lab links, sources and unknown languages; percentages round',
      () {
    final doc = KnowledgeStudio.create(
        id: 'a',
        title: 'T',
        markdown:
            '```dart example\na\n```\n\n```\nb\n```\n\n```python lab=science\nc\n```');
    final m = CodeSnippetMetrics.of(CodeSnippets.fromDocuments([doc]));
    expect(m.total, 3);
    expect(m.examples, 1);
    expect(m.withLab, 1);
    expect(m.withSource, 0);
    expect(m.unknownLanguage, 1);
    expect(m.byLanguage, {'dart': 1, 'نص': 1, 'python': 1});
    expect(CodeSnippetMetrics.percent(1, 3), 33);
    expect(CodeSnippetMetrics.percent(0, 0), 0);
  });

  test(
      'a priority row is valid, reads back, and a bad priority or log is refused',
      () {
    final doc =
        KnowledgeStudio.create(id: 'a', title: 'T', markdown: '```\na\n```');
    final s = CodeSnippets.fromDocuments([doc]).single;
    final row = CodeSnippetMeta.setPriority([], s, 'high',
        now: DateTime.utc(2026, 1, 1));
    expect(CodeSnippetMeta.validate([row]), isEmpty);
    expect(CodeSnippetMeta.priorityOf([row], s), 'high');
    expect((row['changeLog'] as List).length, 1);
    expect(() => CodeSnippetMeta.setPriority([], s, 'urgent'),
        throwsFormatException);
    expect(
        CodeSnippetMeta.validate([
          {...row, 'priority': 'urgent'}
        ]),
        isNotEmpty);
    expect(
        CodeSnippetMeta.validate([
          {...row, 'changeLog': 'x'}
        ]),
        isNotEmpty);
  });

  test('snippets sort by priority, keeping document order within a priority',
      () {
    final doc = KnowledgeStudio.create(
        id: 'a',
        title: 'T',
        markdown: '```\na\n```\n\n```\nb\n```\n\n```\nc\n```');
    final list = CodeSnippets.fromDocuments([doc]);
    final row = CodeSnippetMeta.setPriority([], list[1], 'high');
    final sorted = CodeSnippetMeta.sortByPriority(list, [row]);
    expect(sorted.map((s) => s.content).toList(), ['b', 'a', 'c']);
  });

  test('replacing rows keeps the others and replaces the updated one', () {
    final doc = KnowledgeStudio.create(
        id: 'a', title: 'T', markdown: '```\na\n```\n\n```\nb\n```');
    final list = CodeSnippets.fromDocuments([doc]);
    final first = CodeSnippetMeta.setPriority([], list[0], 'low');
    final second = CodeSnippetMeta.setPriority([first], list[0], 'high');
    final merged = CodeSnippetMeta.replaceRows([first], [second]);
    expect(merged.length, 1);
    expect(merged.single['priority'], 'high');
    expect((merged.single['changeLog'] as List).length, 2);
  });

  test('the snippet view defaults, falls back when damaged, and round-trips',
      () {
    final view = CodeSnippets.readView(null);
    expect(view['layout'], 'list');
    expect(view['density'], 'comfortable');
    expect(view['fields'], CodeSnippets.viewFields);
    expect(CodeSnippets.readView('{bad')['layout'], 'list');
    final saved = CodeSnippets.readView(
        CodeSnippets.encodeView('cards', 'compact', ['lab', 'nope', 'source']));
    expect(saved['layout'], 'cards');
    expect(saved['density'], 'compact');
    expect(saved['fields'], ['lab', 'source']);
  });

  test(
      'a colour is stored per snippet, validated, and does not change its priority',
      () {
    final doc =
        KnowledgeStudio.create(id: 'a', title: 'T', markdown: '```\na\n```');
    final s = CodeSnippets.fromDocuments([doc]).single;
    final row =
        CodeSnippetMeta.setColor([], s, 'teal', now: DateTime.utc(2026, 1, 1));
    expect(CodeSnippetMeta.colorOf([row], s), 'teal');
    expect(CodeSnippetMeta.priorityOf([row], s), 'normal');
    expect(CodeSnippetMeta.validate([row]), isEmpty);
    expect(
        CodeSnippetMeta.validate([
          {...row, 'color': 'neon'}
        ]),
        isNotEmpty);
    expect(CodeSnippetMeta.colorOf([], s), 'default');
    expect(
        () => CodeSnippetMeta.setColor([], s, 'neon'), throwsFormatException);
  });
}
