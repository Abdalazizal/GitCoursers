import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

Map<String, dynamic> make(String id, {DateTime? at}) => KnowledgeStudio.create(
    id: id,
    title: 'ملخص $id',
    markdown: 'نص $id',
    now: at ?? DateTime.utc(2026, 11, 1));

List<String> ids(List<Map<String, dynamic>> rows) =>
    [for (final r in rows) r['id'] as String];

void main() {
  final day1 = DateTime.utc(2026, 11, 1);
  final day2 = DateTime.utc(2026, 11, 2);

  test(
      'a new summary starts as a draft; one saved before states existed reads as saved',
      () {
    final doc = make('a');
    expect(doc['status'], 'draft');
    final legacy = Map<String, dynamic>.from(doc)..remove('status');
    expect(KnowledgeStudio.statusOf(legacy), 'saved');
  });

  test('allowed next states follow the lifecycle, and none while archived', () {
    final draft = make('a');
    expect(KnowledgeStudio.allowedNext(draft), {'saved'});
    final saved = KnowledgeStudio.transition(draft, 'saved', now: day2);
    expect(KnowledgeStudio.allowedNext(saved), {'draft', 'review'});
    expect(KnowledgeStudio.allowedNext({...saved, 'archived': true}), isEmpty);
  });

  test(
      'the full path draft, saved, review, shared, saved is accepted step by step',
      () {
    var doc = make('a');
    for (final to in ['saved', 'review', 'shared', 'saved']) {
      doc = KnowledgeStudio.transition(doc, to, now: day2);
      expect(doc['status'], to);
    }
  });

  test(
      'a skipped step, the same state, an unknown state and an archived summary are refused',
      () {
    final draft = make('a');
    expect(() => KnowledgeStudio.transition(draft, 'review'), throwsStateError);
    try {
      KnowledgeStudio.transition(draft, 'review');
    } on StateError catch (e) {
      expect(e.message, contains('مباشرة'));
    }
    expect(() => KnowledgeStudio.transition(draft, 'draft'), throwsStateError);
    expect(
        () => KnowledgeStudio.transition(draft, 'published'), throwsStateError);
    expect(
        () => KnowledgeStudio.transition({...draft, 'archived': true}, 'saved'),
        throwsStateError);
  });

  test(
      'a transition changes only the status and the edit time, not content or version',
      () {
    final doc = make('a');
    final moved = KnowledgeStudio.transition(doc, 'saved', now: day2);
    expect(moved['version'], doc['version']);
    expect(moved['markdown'], doc['markdown']);
    expect(moved['updatedAt'], '2026-11-02T00:00:00.000Z');
  });

  test(
      'editing a summary under review or shared returns it to saved; other states stay',
      () {
    var shared = make('a');
    shared = KnowledgeStudio.transition(shared, 'saved');
    shared = KnowledgeStudio.transition(shared, 'review');
    shared = KnowledgeStudio.transition(shared, 'shared');
    final afterShared = KnowledgeStudio.revise(shared,
        title: 'ملخص',
        markdown: 'تعديل',
        folder: 'عام',
        tags: const [],
        sourceRef: '',
        now: day2);
    expect(afterShared['status'], 'saved');

    final review = KnowledgeStudio.transition(
        KnowledgeStudio.transition(make('b'), 'saved'), 'review');
    final afterReview = KnowledgeStudio.revise(review,
        title: 'ملخص',
        markdown: 'تعديل',
        folder: 'عام',
        tags: const [],
        sourceRef: '',
        now: day2);
    expect(afterReview['status'], 'saved');

    final draft = KnowledgeStudio.revise(make('c'),
        title: 'ملخص',
        markdown: 'تعديل',
        folder: 'عام',
        tags: const [],
        sourceRef: '',
        now: day2);
    expect(draft['status'], 'draft');
  });

  test('validation refuses a status outside the lifecycle', () {
    final bad = {...make('a'), 'status': 'published'};
    expect(
        KnowledgeStudio.validate([bad]), contains('حالة الملخص غير صالحة: a'));
  });

  test(
      'the status filter matches the effective status, and an empty filter matches all',
      () {
    final a = make('a', at: day1);
    final b = KnowledgeStudio.transition(
        KnowledgeStudio.transition(
            KnowledgeStudio.transition(make('b', at: day2), 'saved', now: day2),
            'review',
            now: day2),
        'shared',
        now: day2);
    final docs = [a, b];
    expect(ids(KnowledgeStudio.search(docs, status: 'shared')), ['b']);
    expect(ids(KnowledgeStudio.search(docs, status: 'draft')), ['a']);
    expect(ids(KnowledgeStudio.search(docs)), ['b', 'a']);
  });

  test(
      'importing a summary with no status equals one saved as saved; a different status conflicts',
      () {
    final local = Map<String, dynamic>.from(make('a'))..remove('status');
    final sameAsSaved = {...local, 'status': 'saved'};
    final preview = KnowledgeStudio.previewImport([local], [sameAsSaved]);
    expect(preview.identical, 1);
    expect(preview.conflictIds, isEmpty);

    final reviewed = {...local, 'status': 'review'};
    final conflict = KnowledgeStudio.previewImport([local], [reviewed]);
    expect(conflict.conflictIds, ['a']);
  });
}
