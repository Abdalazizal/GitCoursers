import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_search.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_text_match.dart';

void main() {
  test(
      'edit distance counts an insert, a swap of adjacent letters, and an empty side',
      () {
    expect(TextMatch.editDistance('الرياضات', 'الرياضيات'), 1);
    expect(TextMatch.editDistance('كاتب', 'كتاب'), 1);
    expect(TextMatch.editDistance('abc', 'abc'), 0);
    expect(TextMatch.editDistance('', 'ab'), 2);
  });

  test(
      'a word of four letters or more may differ by one letter; a shorter one may not',
      () {
    expect(TextMatch.matches('الرياضات', 'الرياضيات'), isTrue);
    expect(TextMatch.matches('كاتب', 'كتاب'), isTrue);
    expect(TextMatch.matches('بجث', 'بحث'), isFalse);
    expect(TextMatch.matches('فيزياء', 'فيزياء كيمياء'), isFalse);
    expect(TextMatch.matches('نص', ''), isTrue);
  });

  test('a two-word query matches when each word matches, in any order', () {
    expect(TextMatch.matches('الرياضات مدرسة', 'مدرسه الرياضيات'), isTrue);
  });

  test('highlighting marks the near-miss word when there is no exact match',
      () {
    expect(TextMatch.highlight('الرياضات مدرسة', 'الرياضيات'),
        [(text: 'الرياضات', hit: true), (text: ' مدرسة', hit: false)]);
  });

  test('studio search finds a summary through a near-miss word', () {
    final doc = KnowledgeStudio.create(
        id: 'd1',
        title: 'الرياضات',
        markdown: 'x',
        now: DateTime.utc(2026, 1, 1));
    expect(KnowledgeStudio.search([doc], query: 'الرياضيات').length, 1);
    expect(KnowledgeStudio.search([doc], query: 'فيزياء').length, 0);
  });

  test(
      'the subject is the top-level folder, compared after normalisation, and listed once',
      () {
    final made = DateTime.utc(2026, 1, 1);
    final d1 = KnowledgeStudio.create(
        id: 'd1', title: 'أ', markdown: 'x', folder: 'علوم/فيزياء', now: made);
    final d2 = KnowledgeStudio.create(
        id: 'd2', title: 'ب', markdown: 'x', folder: 'أدب', now: made);
    final d3 = KnowledgeStudio.create(
        id: 'd3', title: 'ج', markdown: 'x', folder: 'علوم', now: made);
    expect(KnowledgeSearch.subjectOf(d1), 'علوم');
    expect([
      for (final d in KnowledgeSearch.apply([d1, d2, d3], subject: 'علوم'))
        d['id']
    ], [
      'd1',
      'd3'
    ]);
    expect([
      for (final d in KnowledgeSearch.apply([d1, d2, d3], subject: 'ادب'))
        d['id']
    ], [
      'd2'
    ]);
    expect(KnowledgeSearch.subjects([d1, d2, d3]), ['أدب', 'علوم']);
  });

  test('a saved search may carry a subject, and a bad one is refused', () {
    final row = {
      'id': 's1',
      'name': 'مادة',
      'query': '',
      'folder': '',
      'tags': <String>[],
      'archived': false,
      'status': '',
      'source': '',
      'sort': 'updated',
      'date': 'any',
      'subject': 'علوم',
    };
    expect(KnowledgeSearch.validateSaved([row]), isEmpty);
    expect(
        KnowledgeSearch.validateSaved([
          {...row, 'subject': 5}
        ]),
        isNotEmpty);
  });
}
