import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_tags.dart';

void main() {
  test(
      'counts group spellings that differ only by a diacritic, once per summary',
      () {
    final d1 = KnowledgeStudio.create(
        id: 'd1', title: 'A', markdown: 'x', tags: ['رياضيات', 'فيزياء']);
    final d2 = KnowledgeStudio.create(
        id: 'd2', title: 'B', markdown: 'x', tags: ['رياضيّات', 'رياضيّات']);
    final c = KnowledgeTags.counts([d1, d2]);
    expect(c.map((e) => (e.name, e.count)).toList(),
        [('رياضيات', 2), ('فيزياء', 1)]);
  });

  test(
      'suggestions start with tags that begin with the fragment, skip excluded ones, and need a fragment',
      () {
    final known = ['فيزياء', 'رياضيات', 'رياضة'];
    expect(KnowledgeTags.suggest(known, 'رياض'), ['رياضيات', 'رياضة']);
    expect(
        KnowledgeTags.suggest(known, 'رياض', exclude: ['رياضة']), ['رياضيات']);
    expect(KnowledgeTags.suggest(known, 'ياء'), ['فيزياء']);
    expect(KnowledgeTags.suggest(known, '   '), isEmpty);
  });

  test('a target name is refused when empty, too long, or the same tag', () {
    expect(KnowledgeTags.validateTarget('أ', '  '), isNotNull);
    expect(KnowledgeTags.validateTarget('أ', 'ب' * 49), isNotNull);
    expect(KnowledgeTags.validateTarget('رياضيات', 'رياضيّات'), isNotNull);
    expect(KnowledgeTags.validateTarget('أ', 'ب'), isNull);
  });

  test(
      'merging rewrites every spelling in the summaries that carry it, and removes duplicates',
      () {
    final made = DateTime.utc(2026, 1, 1);
    final d1 = KnowledgeStudio.create(
        id: 'd1',
        title: 'A',
        markdown: 'x',
        tags: ['رياضة', 'فيزياء'],
        now: made);
    final d2 = KnowledgeStudio.create(
        id: 'd2', title: 'B', markdown: 'x', tags: ['فيزياء'], now: made);
    final d3 = KnowledgeStudio.create(
        id: 'd3',
        title: 'C',
        markdown: 'x',
        tags: ['رياضة', 'رياضيات'],
        now: made);
    final r = KnowledgeTags.merge([d1, d2, d3], 'رياضة', 'رياضيات',
        now: DateTime.utc(2026, 2, 1));
    expect(r.changed, 2);
    expect(r.docs[0]['tags'], ['رياضيات', 'فيزياء']);
    expect(r.docs[1], same(d2));
    expect(r.docs[2]['tags'], ['رياضيات']);
    expect(r.docs[0]['version'], 1);
    expect(KnowledgeStudio.validate(r.docs), isEmpty);
  });

  test(
      'merging a tag no summary carries changes nothing, and a bad target is refused',
      () {
    final d1 = KnowledgeStudio.create(
        id: 'd1', title: 'A', markdown: 'x', tags: ['فيزياء']);
    expect(KnowledgeTags.merge([d1], 'غائب', 'جديد').changed, 0);
    expect(
        () => KnowledgeTags.merge([d1], 'فيزياء', ' '), throwsFormatException);
  });

  test('suggestions are capped at 8, in the order they were known', () {
    final known = [for (var i = 0; i < 10; i++) 'وسم$i'];
    expect(KnowledgeTags.suggest(known, 'وسم'),
        ['وسم0', 'وسم1', 'وسم2', 'وسم3', 'وسم4', 'وسم5', 'وسم6', 'وسم7']);
    expect(KnowledgeTags.maxSuggestions, 8);
  });

  test(
      'suggestions show one entry per spelling: the diacritic variant is not repeated',
      () {
    final known = ['رياضيات', 'رياضيّات', 'رياضة'];
    expect(KnowledgeTags.suggest(known, 'رياض'), ['رياضيات', 'رياضة']);
  });

  test(
      'a merge changes only the summaries it touches: their update time moves, versions do not',
      () {
    final made = DateTime.utc(2026, 1, 1);
    final d1 = KnowledgeStudio.create(
        id: 'd1', title: 'A', markdown: 'x', tags: ['رياضة'], now: made);
    final d2 = KnowledgeStudio.create(
        id: 'd2', title: 'B', markdown: 'x', tags: ['فيزياء'], now: made);
    final r = KnowledgeTags.merge([d1, d2], 'رياضة', 'رياضيات',
        now: DateTime.utc(2026, 2, 1));
    expect(r.docs[0]['updatedAt'], '2026-02-01T00:00:00.000Z');
    expect(r.docs[0]['updatedAt'], isNot(d1['updatedAt']));
    expect((r.docs[0]['revisions'] as List).length,
        (d1['revisions'] as List).length);
    expect(r.docs[1]['updatedAt'], d2['updatedAt']);
  });

  test('merging into a tag the summary already has keeps one copy', () {
    final d = KnowledgeStudio.create(
        id: 'd1', title: 'A', markdown: 'x', tags: ['رياضة', 'فيزياء']);
    final r = KnowledgeTags.merge([d], 'رياضة', 'فيزياء');
    expect(r.changed, 1);
    expect(r.docs[0]['tags'], ['فيزياء']);
  });
}
