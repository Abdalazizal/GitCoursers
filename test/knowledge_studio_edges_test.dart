import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

void main() {
  final first = DateTime.utc(2026, 11, 1);

  test('a blank title or an empty folder is refused at creation', () {
    expect(
        () => KnowledgeStudio.create(
            id: 'a', title: '   ', markdown: '', now: first),
        throwsFormatException);
    expect(
        () => KnowledgeStudio.create(
            id: 'a', title: 'ملخص', markdown: '', folder: '  ', now: first),
        throwsFormatException);
  });

  test('source reference: 1000 characters pass, 1001 fail', () {
    expect(
        () => KnowledgeStudio.create(
            id: 'a',
            title: 'ملخص',
            markdown: '',
            sourceRef: 'م' * 1000,
            now: first),
        returnsNormally);
    expect(
        () => KnowledgeStudio.create(
            id: 'a',
            title: 'ملخص',
            markdown: '',
            sourceRef: 'م' * 1001,
            now: first),
        throwsFormatException);
  });

  test('tags: 20 distinct pass, 21 fail; 48 characters pass, 49 fail', () {
    final twenty = [for (var i = 0; i < 20; i++) 'tag$i'];
    final twentyOne = [for (var i = 0; i < 21; i++) 'tag$i'];
    expect(
        () => KnowledgeStudio.create(
            id: 'a', title: 'ملخص', markdown: '', tags: twenty, now: first),
        returnsNormally);
    expect(
        () => KnowledgeStudio.create(
            id: 'a', title: 'ملخص', markdown: '', tags: twentyOne, now: first),
        throwsFormatException);
    expect(
        () => KnowledgeStudio.create(
            id: 'a', title: 'ملخص', markdown: '', tags: ['و' * 48], now: first),
        returnsNormally);
    expect(
        () => KnowledgeStudio.create(
            id: 'a', title: 'ملخص', markdown: '', tags: ['و' * 49], now: first),
        throwsFormatException);
  });

  test(
      'duplicate tags differing in case or spacing keep only the first spelling',
      () {
    expect(KnowledgeStudio.cleanTags(['Networks', 'networks ', '  NETWORKS']),
        ['Networks']);
  });

  test('revision history keeps the newest 20 snapshots after 21 edits', () {
    var doc = KnowledgeStudio.create(
        id: 'a', title: 'ملخص', markdown: 'v1', now: first);
    for (var i = 2; i <= 22; i++) {
      doc = KnowledgeStudio.revise(doc,
          title: 'ملخص',
          markdown: 'v$i',
          folder: 'عام',
          tags: const [],
          sourceRef: '',
          now: first);
    }
    // Versions 1 to 21 were snapshotted; the oldest one (version 1) is dropped.
    expect(doc['version'], 22);
    final revisions = doc['revisions'] as List;
    expect(revisions, hasLength(20));
    expect((revisions.first as Map)['version'], 2);
    expect((revisions.last as Map)['version'], 21);
  });

  test(
      'a tag search matches after normalisation and an empty tag filters nothing',
      () {
    final docs = [
      KnowledgeStudio.create(
          id: 'a', title: 'أ', markdown: '', tags: ['Networks'], now: first),
    ];
    expect(KnowledgeStudio.search(docs, tag: 'networks'), hasLength(1));
    expect(KnowledgeStudio.search(docs, tag: 'Network'), isEmpty);
    expect(KnowledgeStudio.search(docs, tag: ''), hasLength(1));
  });

  test('updatedSince is inclusive and results are newest first', () {
    final docs = [
      KnowledgeStudio.create(id: 'a', title: 'أ', markdown: '', now: first),
      KnowledgeStudio.create(
          id: 'b', title: 'ب', markdown: '', now: DateTime.utc(2026, 11, 10)),
    ];
    List<String> ids(List<Map<String, dynamic>> rows) =>
        [for (final r in rows) r['id'] as String];
    expect(
        ids(KnowledgeStudio.search(docs,
            updatedSince: DateTime.utc(2026, 11, 5))),
        ['b']);
    expect(
        ids(KnowledgeStudio.search(docs,
            updatedSince: DateTime.utc(2026, 11, 1))),
        ['b', 'a']);
  });

  test(
      'the 4 MB import limit counts UTF-8 bytes, so long Arabic text is refused',
      () {
    // 2097153 Arabic letters take 2 bytes each: 4194306 bytes, which is over the limit.
    final tooLong = 'ا' * (2 * 1024 * 1024 + 1);
    expect(() => KnowledgeStudio.readJson(tooLong), throwsFormatException);
  });
}
