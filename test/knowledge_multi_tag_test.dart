import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

void main() {
  final made = DateTime.utc(2026, 1, 1);
  final docs = [
    KnowledgeStudio.create(
        id: 'd1',
        title: 'أ',
        markdown: 'x',
        tags: ['رياضيات', 'فيزياء'],
        now: made),
    KnowledgeStudio.create(
        id: 'd2', title: 'ب', markdown: 'x', tags: ['رياضيات'], now: made),
    KnowledgeStudio.create(
        id: 'd3',
        title: 'ج',
        markdown: 'x',
        tags: ['فيزياء', 'كيمياء'],
        now: made),
  ];
  Set<Object?> ids(List<Map<String, dynamic>> r) =>
      {for (final d in r) d['id']};

  test('no tag filter returns every active summary', () {
    expect(
        ids(KnowledgeStudio.search(docs, tags: const [])), {'d1', 'd2', 'd3'});
  });

  test('several tags must all be present', () {
    expect(
        ids(KnowledgeStudio.search(docs, tags: ['رياضيات', 'فيزياء'])), {'d1'});
    expect(ids(KnowledgeStudio.search(docs, tags: ['فيزياء'])), {'d1', 'd3'});
    expect(
        ids(KnowledgeStudio.search(docs, tags: ['فيزياء', 'كيمياء'])), {'d3'});
  });

  test(
      'the single tag argument combines with the list, and an unknown tag matches nothing',
      () {
    expect(ids(KnowledgeStudio.search(docs, tag: 'رياضيات', tags: ['فيزياء'])),
        {'d1'});
    expect(KnowledgeStudio.search(docs, tags: ['غير موجود']), isEmpty);
  });

  test('tags match after normalisation, and blank tag names are ignored', () {
    expect(ids(KnowledgeStudio.search(docs, tags: ['رياضيّات'])), {'d1', 'd2'});
    expect(ids(KnowledgeStudio.search(docs, tags: ['  '])), {'d1', 'd2', 'd3'});
  });
}
