import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_folders.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

Map<String, dynamic> doc(String id, String title, String folder,
        {bool archived = false}) =>
    {
      ...KnowledgeStudio.create(
          id: id,
          title: title,
          markdown: 'x',
          folder: folder,
          now: DateTime.utc(2026, 1, 1)),
      'archived': archived
    };

void main() {
  test('paths are cleaned: segments trimmed, empty ones dropped', () {
    expect(
        KnowledgeFolders.normalizePath(' عام / رياضيات //  '), 'عام/رياضيات');
    expect(KnowledgeFolders.normalizePath('   '), '');
  });

  test('path rules: empty, too deep, long segment, long path are refused', () {
    expect(KnowledgeFolders.validatePath('  / '), isNotNull);
    expect(KnowledgeFolders.validatePath('a/b/c/d/e'), isNotNull);
    expect(KnowledgeFolders.validatePath('أ' * 41), isNotNull);
    expect(KnowledgeFolders.validatePath('أ' * 40), isNull);
    expect(KnowledgeFolders.validatePath('${'أ' * 40}/${'ب' * 40}'), isNotNull);
    expect(KnowledgeFolders.validatePath('a/b/c/d'), isNull);
  });

  test('a folder is within its base only at a segment boundary', () {
    expect(KnowledgeFolders.isWithin('عام/رياضيات', 'عام'), isTrue);
    expect(KnowledgeFolders.isWithin('عام', 'عام'), isTrue);
    expect(KnowledgeFolders.isWithin('عامة', 'عام'), isFalse);
  });

  test('tree lists parents, counts own and total, and keeps tree order', () {
    final docs = [
      doc('d1', 'أ', 'عام/رياضيات'),
      doc('d2', 'ب', 'عام/رياضيات'),
      doc('d3', 'ج', 'عام'),
      doc('d4', 'د', 'علوم'),
    ];
    final t = KnowledgeFolders.tree(docs);
    expect(t.map((e) => (e.path, e.depth, e.own, e.total)).toList(), [
      ('عام', 0, 1, 3),
      ('عام/رياضيات', 1, 2, 2),
      ('علوم', 0, 1, 1),
    ]);
    final implicit = KnowledgeFolders.tree([doc('d5', 'هـ', 'س/ص')]);
    expect(implicit.map((e) => (e.path, e.own, e.total)).toList(),
        [('س', 0, 1), ('س/ص', 1, 1)]);
  });

  test('moving keeps the summary searchable globally and creates no version',
      () {
    final docs = [doc('d1', 'مقدمة', 'عام')];
    final moved = KnowledgeFolders.move(docs, {'d1'}, 'علوم',
        now: DateTime.utc(2026, 2, 1));
    expect(moved.changed, 1);
    expect(moved.docs[0]['folder'], 'علوم');
    expect(moved.docs[0]['version'], 1);
    expect(KnowledgeStudio.search(moved.docs, folder: 'علوم').length, 1);
    expect(KnowledgeStudio.search(moved.docs, folder: 'عام').length, 0);
    expect(KnowledgeStudio.search(moved.docs, query: 'مقدمة').length, 1);
    expect(KnowledgeFolders.move(moved.docs, {'d1'}, 'علوم').changed, 0);
    expect(
        () => KnowledgeFolders.move(docs, {'d1'}, ' '), throwsFormatException);
  });

  test(
      'renaming a folder rewrites it and every folder below it, not its siblings',
      () {
    final docs = [
      doc('d1', 'أ', 'عام'),
      doc('d2', 'ب', 'عام/رياضيات'),
      doc('d3', 'ج', 'عام/رياضيات'),
      doc('d4', 'د', 'علوم'),
    ];
    final r = KnowledgeFolders.rename(docs, 'عام', 'تعليم');
    expect(r.changed, 3);
    expect(r.docs.map((d) => d['folder']).toList(),
        ['تعليم', 'تعليم/رياضيات', 'تعليم/رياضيات', 'علوم']);
    expect(() => KnowledgeFolders.rename(docs, 'عام', 'عام/فرعي'),
        throwsFormatException);
    expect(
        () => KnowledgeFolders.rename(
            [doc('d9', 'هـ', 'أ/ب/ج/د')], 'أ/ب/ج/د', 'أ/ب/ج/د/ه'),
        throwsFormatException);
    expect(
        KnowledgeFolders.rename([doc('d9', 'هـ', 'أ/ب/ج')], 'أ/ب/ج', 'س')
            .docs[0]['folder'],
        'س');
    expect(() => KnowledgeFolders.rename(docs, 'عام/رياضيات', 'أ/ب/ج/د/ه'),
        throwsFormatException);
  });

  test(
      'duplicates group active summaries with the same title in the same folder only',
      () {
    final docs = [
      doc('d1', 'مقدمة', 'عام'),
      doc('d2', 'مقدمة', 'عام'),
      doc('d3', 'مقدمة', 'علوم'),
      doc('d4', 'مقدمة', 'عام', archived: true),
    ];
    final groups = KnowledgeFolders.duplicates(docs);
    expect(groups.length, 1);
    expect(groups.first.map((d) => d['id']).toList(), ['d1', 'd2']);
  });
}
