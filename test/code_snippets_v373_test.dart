import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/code_snippets.dart';

void main() {
  test('يستخرج المقتطفات فعلاً من Markdown ويحتفظ بمصدرها', () {
    final doc = KnowledgeStudio.create(
        id: 'summary_1',
        title: 'Dart',
        markdown:
            'نص\n```dart\nvoid main() {}\n```\n\n```python\nprint(1)\n```',
        sourceRef: 'محاضرة 1');
    final all = CodeSnippets.fromDocuments([doc]);
    expect(all.length, 2);
    expect(all.first.language, 'dart');
    expect(all.first.content, 'void main() {}');
    expect(all.last.sourceRef, 'محاضرة 1');
    expect(CodeSnippets.fromDocuments([doc], query: 'python').length, 1);
    expect(CodeSnippets.fromDocuments([doc], query: 'not-found'), isEmpty);
  });
  test('لا يعرض الملخصات المؤرشفة افتراضيا', () {
    final doc = KnowledgeStudio.create(
        id: 'a', title: 'Code', markdown: '```\nprint(1)\n```');
    final archived = {...doc, 'archived': true};
    expect(CodeSnippets.fromDocuments([archived]), isEmpty);
    expect(CodeSnippets.fromDocuments([archived], includeArchived: true).length,
        1);
  });
}
