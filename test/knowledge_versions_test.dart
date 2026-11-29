import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_versions.dart';

/// v1: title 'أ', 'A\nB\nC'. v2: same title, 'A\nX\nC'. v3 (current): title 'ب', same text as v2.
Map<String, dynamic> threeVersions() {
  final t0 = DateTime.utc(2026, 1, 1),
      t1 = DateTime.utc(2026, 1, 2),
      t2 = DateTime.utc(2026, 1, 3);
  final v1 =
      KnowledgeStudio.create(id: 'd', title: 'أ', markdown: 'A\nB\nC', now: t0);
  final v2 = KnowledgeStudio.revise(v1,
      title: 'أ',
      markdown: 'A\nX\nC',
      folder: 'عام',
      tags: const [],
      sourceRef: '',
      now: t1);
  return KnowledgeStudio.revise(v2,
      title: 'ب',
      markdown: 'A\nX\nC',
      folder: 'عام',
      tags: const [],
      sourceRef: '',
      now: t2);
}

void main() {
  test(
      'timeline lists every version newest first, with the current one flagged',
      () {
    final t = KnowledgeVersions.timeline(threeVersions());
    expect(t.map((v) => v['version']).toList(), [3, 2, 1]);
    expect(t.map((v) => v['current']).toList(), [true, false, false]);
  });

  test('a missing version has no snapshot', () {
    expect(KnowledgeVersions.snapshot(threeVersions(), 9), isNull);
    expect(
        KnowledgeVersions.snapshot(threeVersions(), 2)!['markdown'], 'A\nX\nC');
  });

  test('the line diff keeps common lines and orders removals before additions',
      () {
    expect(KnowledgeVersions.diffLines(['A', 'B', 'C'], ['A', 'X', 'C']), [
      (op: ' ', text: 'A'),
      (op: '-', text: 'B'),
      (op: '+', text: 'X'),
      (op: ' ', text: 'C')
    ]);
  });

  test('a diff against an empty side is all removals or all additions', () {
    expect(KnowledgeVersions.diffLines(['A'], []), [(op: '-', text: 'A')]);
    expect(KnowledgeVersions.diffLines([], ['A']), [(op: '+', text: 'A')]);
  });

  test(
      'comparing v1 with the current version reports the title and the text change',
      () {
    final diff = KnowledgeVersions.compare(threeVersions(), 1, 3);
    expect(diff.changedFields, ['title']);
    expect(diff.lines, [
      (op: ' ', text: 'A'),
      (op: '-', text: 'B'),
      (op: '+', text: 'X'),
      (op: ' ', text: 'C')
    ]);
  });

  test('comparing a version with itself reports nothing changed', () {
    final diff = KnowledgeVersions.compare(threeVersions(), 3, 3);
    expect(diff.changedFields, isEmpty);
    expect(diff.lines.every((l) => l.op == ' '), isTrue);
  });

  test('a missing version throws StateError', () {
    expect(() => KnowledgeVersions.compare(threeVersions(), 9, 3),
        throwsStateError);
  });

  test('text longer than the comparison limit throws FormatException', () {
    final big = KnowledgeStudio.create(
        id: 'b',
        title: 'ب',
        markdown: List.generate(5001, (i) => 'س$i').join('\n'),
        now: DateTime.utc(2026, 1, 1));
    expect(() => KnowledgeVersions.compare(big, 1, 1), throwsFormatException);
  });

  test('a long text with one change is compared without the middle limit', () {
    final a = List.generate(3000, (i) => 'L$i');
    final b = [...a]..[1500] = 'X';
    final ops = KnowledgeVersions.diffLines(a, b);
    expect(ops.length, 3001);
    expect(ops[1500], (op: '-', text: 'L1500'));
    expect(ops[1501], (op: '+', text: 'X'));
  });

  test('a changed middle larger than the limit throws FormatException', () {
    final a = List.generate(2001, (i) => 'a$i');
    final b = List.generate(2001, (i) => 'b$i');
    expect(() => KnowledgeVersions.diffLines(a, b), throwsFormatException);
  });

  test('a large rewrite within the limit is still a correct diff', () {
    final a = List.generate(1000, (i) => 'a$i');
    final b = List.generate(1000, (i) => 'b$i');
    final ops = KnowledgeVersions.diffLines(a, b);
    expect(ops.where((o) => o.op == '-').map((o) => o.text).toList(), a);
    expect(ops.where((o) => o.op == '+').map((o) => o.text).toList(), b);
  });

  test('empty sides give only additions or only removals, in order', () {
    expect(KnowledgeVersions.diffLines([], ['A', 'B', 'C']),
        [(op: '+', text: 'A'), (op: '+', text: 'B'), (op: '+', text: 'C')]);
    expect(KnowledgeVersions.diffLines(['A', 'B'], []),
        [(op: '-', text: 'A'), (op: '-', text: 'B')]);
  });

  test(
      'a merge takes each field from the chosen version, the rest from the second one',
      () {
    final doc = threeVersions();
    expect(KnowledgeVersions.mergedFields(doc, 1, 3, {})['title'], 'ب');
    expect(KnowledgeVersions.mergedFields(doc, 1, 3, {'title'})['title'], 'أ');
    expect(
        () => KnowledgeVersions.mergedFields(doc, 9, 3, {}), throwsStateError);
  });

  test('tag comparison ignores order and Arabic letter variants', () {
    final doc = KnowledgeStudio.create(
        id: 'g',
        title: 'ت',
        markdown: 'x',
        tags: ['رياضيات', 'علوم'],
        now: DateTime.utc(2026, 1, 1));
    final changed = KnowledgeStudio.revise(doc,
        title: 'ت',
        markdown: 'x',
        folder: 'عام',
        tags: ['علوم', 'رياضيّات'],
        sourceRef: '',
        now: DateTime.utc(2026, 1, 2));
    expect(KnowledgeVersions.compare(changed, 1, 2).changedFields, isEmpty);
  });

  test(
      'merge: the default keeps the newer text, and each choice takes one side',
      () {
    final lines = KnowledgeVersions.diffLines(['A', 'B', 'C'], ['A', 'X', 'C']);
    expect(KnowledgeVersions.mergeText(lines, {}), 'A\nX\nC');
    expect(KnowledgeVersions.mergeText(lines, {1}), 'A\nB\nX\nC');
    expect(KnowledgeVersions.mergeText(lines, {1, 2}), 'A\nB\nC');
  });

  test('two old versions can be compared with each other', () {
    final diff = KnowledgeVersions.compare(threeVersions(), 1, 2);
    expect(diff.changedFields, isEmpty);
    expect(diff.lines, [
      (op: ' ', text: 'A'),
      (op: '-', text: 'B'),
      (op: '+', text: 'X'),
      (op: ' ', text: 'C')
    ]);
  });

  test('the editor label is trimmed, optional, and limited in length', () {
    expect(KnowledgeEditor.clean(null), '');
    expect(KnowledgeEditor.clean('  أحمد  '), 'أحمد');
    expect(KnowledgeEditor.validate('أ' * KnowledgeStudio.maxEditorLength),
        isNull);
    expect(
        KnowledgeEditor.validate('أ' * (KnowledgeStudio.maxEditorLength + 1)),
        isNotNull);
  });

  test(
      'a revision records its editor, and an older revision without one reads as empty',
      () {
    final t = DateTime.utc(2026, 2, 1);
    final v1 = KnowledgeStudio.create(
        id: 'e', title: 'ت', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    final v2 = KnowledgeStudio.revise(v1,
        title: 'ت',
        markdown: 'y',
        folder: 'عام',
        tags: const [],
        sourceRef: '',
        now: t,
        editor: 'سارة');
    expect(v2['editor'], 'سارة');
    expect((v2['revisions'] as List).single['editor'], '');
    final back = KnowledgeStudio.restore(v2, 1, now: t, editor: 'خالد');
    expect(back['editor'], 'خالد');
    expect(back['markdown'], 'x');
  });

  test('an editor label over the limit is rejected by the studio', () {
    final v1 = KnowledgeStudio.create(
        id: 'e', title: 'ت', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    expect(
        () => KnowledgeStudio.revise(v1,
            title: 'ت',
            markdown: 'y',
            folder: 'عام',
            tags: const [],
            sourceRef: '',
            now: DateTime.utc(2026, 2, 1),
            editor: 'أ' * (KnowledgeStudio.maxEditorLength + 1)),
        throwsFormatException);
  });

  test(
      'beyond the changed-line limit the diff is coarse and the merge still takes a whole text',
      () {
    final v1 = KnowledgeStudio.create(
        id: 'c',
        title: 'ت',
        markdown: List.generate(2000, (i) => 'a$i').join('\n'),
        now: DateTime.utc(2026, 1, 1));
    final v2 = KnowledgeStudio.revise(v1,
        title: 'ت',
        markdown: List.generate(2000, (i) => 'b$i').join('\n'),
        folder: 'عام',
        tags: const [],
        sourceRef: '',
        now: DateTime.utc(2026, 1, 2));
    final diff = KnowledgeVersions.compare(v2, 1, 2);
    expect(diff.coarse, isTrue);
    expect(diff.lines.length, 4000);
    expect(KnowledgeVersions.mergeText(diff.lines, {}), v2['markdown']);
  });

  test('a small change is not coarse', () {
    expect(KnowledgeVersions.compare(threeVersions(), 1, 3).coarse, isFalse);
  });
}
