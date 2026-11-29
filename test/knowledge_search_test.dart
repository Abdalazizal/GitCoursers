import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_search.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

Map<String, dynamic> doc(String id, String title, String updated,
        {int version = 1, String source = ''}) =>
    {
      ...KnowledgeStudio.create(
          id: id,
          title: title,
          markdown: 'x',
          sourceRef: source,
          now: DateTime.parse(updated)),
      'version': version
    };

Map<String, dynamic> saved(String name,
        {String query = '', String sort = 'updated', String date = 'any'}) =>
    {
      'id': 'saved_$name',
      'name': name,
      'query': query,
      'folder': '',
      'tags': <String>[],
      'archived': false,
      'status': '',
      'source': '',
      'sort': sort,
      'date': date,
      'updatedAt': '2026-01-01T00:00:00.000Z',
    };

void main() {
  test(
      'highlight marks the matching run in the original text, ignoring diacritics',
      () {
    expect(KnowledgeSearch.highlight('مدرسة الرياضيات', 'مدرسه'),
        [(text: 'مدرسة', hit: true), (text: ' الرياضيات', hit: false)]);
    expect(KnowledgeSearch.highlight('مَدرسة', 'مدرسه'),
        [(text: 'مَدرسة', hit: true)]);
    expect(KnowledgeSearch.highlight('بحث بحث', 'بحث'), [
      (text: 'بحث', hit: true),
      (text: ' ', hit: false),
      (text: 'بحث', hit: true)
    ]);
  });

  test('no query or no match leaves the text whole and unmarked', () {
    expect(KnowledgeSearch.highlight('نص', '  '), [(text: 'نص', hit: false)]);
    expect(KnowledgeSearch.highlight('نص', 'غير'), [(text: 'نص', hit: false)]);
    expect(KnowledgeSearch.highlight('', 'نص'), [(text: '', hit: false)]);
  });

  test(
      'sorting modes order by date, title, and version, and stay stable on ties',
      () {
    final docs = [
      doc('b', 'ب', '2026-02-01T00:00:00Z', version: 2),
      doc('a', 'أ', '2026-01-01T00:00:00Z', version: 3),
      doc('c', 'ج', '2026-03-01T00:00:00Z', version: 1),
    ];
    List<String> ids(String mode) =>
        [for (final d in KnowledgeSearch.sortBy(docs, mode)) d['id'] as String];
    expect(ids('updated'), ['c', 'b', 'a']);
    expect(ids('oldest'), ['a', 'b', 'c']);
    expect(ids('title'), ['a', 'b', 'c']);
    expect(ids('version'), ['a', 'b', 'c']);
    final same = [
      doc('p', 'ن', '2026-01-01T00:00:00Z'),
      doc('q', 'ن', '2026-01-01T00:00:00Z')
    ];
    expect([for (final d in KnowledgeSearch.sortBy(same, 'title')) d['id']],
        ['p', 'q']);
  });

  test(
      'source and date filters narrow the list, and an unknown sort falls back to updated',
      () {
    final docs = [
      doc('d1', 'أ', '2026-03-10T00:00:00Z', source: 'كتاب الفيزياء، صفحة 8'),
      doc('d2', 'ب', '2026-01-01T00:00:00Z', source: 'مقالة'),
    ];
    expect([
      for (final d in KnowledgeSearch.apply(docs, source: 'فيزياء')) d['id']
    ], [
      'd1'
    ]);
    expect([
      for (final d in KnowledgeSearch.apply(docs,
          updatedSince: DateTime.utc(2026, 2, 1)))
        d['id']
    ], [
      'd1'
    ]);
    expect([
      for (final d in KnowledgeSearch.apply(docs, sort: 'غير معروف')) d['id']
    ], [
      'd1',
      'd2'
    ]);
  });

  test('saved searches keep one entry per name, and refuse bad values', () {
    final made = DateTime.utc(2026, 4, 1);
    var rows = KnowledgeSearch.upsertSaved([],
        name: 'بحثي',
        now: made,
        filters: {
          'query': 'أ',
          'folder': '',
          'tags': <String>[],
          'archived': false,
          'status': '',
          'source': '',
          'sort': 'updated',
          'date': 'any'
        });
    rows =
        KnowledgeSearch.upsertSaved(rows, name: ' بحثيّ ', now: made, filters: {
      'query': 'ب',
      'folder': '',
      'tags': <String>[],
      'archived': false,
      'status': '',
      'source': '',
      'sort': 'title',
      'date': 'week'
    });
    expect(rows.length, 1);
    expect(rows.first['query'], 'ب');
    expect(rows.first['sort'], 'title');
    expect(KnowledgeSearch.validateSaved(rows), isEmpty);
    expect(
        KnowledgeSearch.validateSaved([saved('x', sort: 'مجهول')]), isNotEmpty);
    expect(KnowledgeSearch.validateSaved([saved('x'), saved('x')]), isNotEmpty);
    expect(() => KnowledgeSearch.upsertSaved([], name: '  ', filters: const {}),
        throwsFormatException);
    expect(
        KnowledgeSearch.removeSaved(rows, rows.first['id'] as String), isEmpty);
  });
}
