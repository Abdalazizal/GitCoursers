import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_folder_policy.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_studio.dart';

Map<String, dynamic> view(String path, {String? layout, String? density}) => {
      'id': path,
      'path': path,
      'layout': layout,
      'density': density,
      'updatedAt': '2026-01-01T00:00:00.000Z'
    };

void main() {
  final made = DateTime.utc(2026, 1, 1);

  test(
      'valid view rows pass; bad path, mismatched id, duplicate, unknown value, empty row fail',
      () {
    expect(FolderViews.validate([view('عام', layout: 'cards')]), isEmpty);
    expect(FolderViews.validate([view('عام/', layout: 'cards')]), isNotEmpty);
    expect(
        FolderViews.validate([
          {...view('عام', layout: 'cards'), 'id': 'x'}
        ]),
        isNotEmpty);
    expect(
        FolderViews.validate(
            [view('عام', layout: 'cards'), view('عام', density: 'compact')]),
        isNotEmpty);
    expect(FolderViews.validate([view('عام', layout: 'table')]), isNotEmpty);
    expect(FolderViews.validate([view('عام', density: 'huge')]), isNotEmpty);
    expect(FolderViews.validate([view('عام')]), isNotEmpty);
    expect(
        FolderViews.validate([
          {...view('عام'), 'template': 'محاضرة'}
        ]),
        isEmpty);
    expect(
        FolderViews.validate([
          {...view('عام'), 'template': 'غير موجود'}
        ]),
        isNotEmpty);
  });

  test(
      'a folder template is inherited like the other choices, and a template-only folder is valid',
      () {
    final rows = [
      {...view('عام'), 'template': 'مادة'},
      view('عام/رياضيات', layout: 'cards')
    ];
    final child = FolderViews.effective(rows, 'عام/رياضيات/جبر');
    expect((child.layout, child.template, child.source),
        ('cards', 'مادة', 'عام/رياضيات'));
    expect(FolderViews.effective(rows, 'علوم').template, isNull);
    final only = FolderViews.set([], 'علوم', template: 'بحث', now: made);
    expect(only.length, 1);
    expect(FolderViews.effective(only, 'علوم/فرعي').template, 'بحث');
    expect(FolderViews.set(only, 'علوم', template: null).isEmpty, isTrue);
    expect(() => FolderViews.set([], 'علوم', template: 'غير موجود'),
        throwsFormatException);
  });

  test('a folder inherits each field from its nearest ancestor that sets it',
      () {
    final rows = [
      view('عام', layout: 'cards'),
      view('عام/رياضيات', density: 'compact')
    ];
    final deep = FolderViews.effective(rows, 'عام/رياضيات/جبر');
    expect((deep.layout, deep.density, deep.source),
        ('cards', 'compact', 'عام/رياضيات'));
    final other = FolderViews.effective(rows, 'علوم');
    expect((other.layout, other.density, other.source),
        ('list', 'comfortable', ''));
    final parent = FolderViews.effective(rows, 'عام');
    expect((parent.layout, parent.density, parent.source),
        ('cards', 'comfortable', 'عام'));
  });

  test('setting a folder replaces its row, and clearing both fields removes it',
      () {
    var rows = FolderViews.set([], 'عام', layout: 'cards', now: made);
    expect(rows.length, 1);
    rows = FolderViews.set(rows, 'عام', density: 'compact', now: made);
    expect(rows.length, 1);
    expect(rows.first['density'], 'compact');
    rows = FolderViews.set(rows, 'عام', layout: null, density: null);
    expect(rows, isEmpty);
    expect(
        () => FolderViews.set([], ' ', layout: 'cards'), throwsFormatException);
    expect(() => FolderViews.set([], 'عام', layout: 'table'),
        throwsFormatException);
  });

  test(
      'renaming a folder moves its choices with it, and drops a choice it replaces',
      () {
    final rows = [
      view('عام', layout: 'cards'),
      view('عام/رياضيات', density: 'compact'),
      view('تعليم', layout: 'list')
    ];
    final moved = FolderViews.renamePaths(rows, 'عام', 'تعليم');
    expect(moved.map((r) => r['path']).toList(), ['تعليم', 'تعليم/رياضيات']);
    expect(moved.first['layout'], 'cards');
    expect(moved.first['layout'] == 'list', isFalse);
    expect(FolderViews.validate(moved), isEmpty);
  });

  test(
      'metrics count active summaries by status, stale drafts, untagged, and versions',
      () {
    final d1 = KnowledgeStudio.create(
        id: 'd1',
        title: 'أ',
        markdown: 'x',
        folder: 'عام',
        now: DateTime.utc(2026, 1, 1));
    final d2 = {
      ...KnowledgeStudio.create(
          id: 'd2',
          title: 'ب',
          markdown: 'x',
          folder: 'عام/رياضيات',
          tags: ['رياضيات'],
          now: DateTime.utc(2026, 2, 25)),
      'status': 'saved'
    };
    final d3 = {
      ...KnowledgeStudio.create(
          id: 'd3',
          title: 'ج',
          markdown: 'x',
          folder: 'عام',
          now: DateTime.utc(2026, 2, 25)),
      'archived': true
    };
    final m =
        FolderViews.metrics([d1, d2, d3], 'عام', now: DateTime.utc(2026, 3, 1));
    expect(m.total, 2);
    expect(m.archived, 1);
    expect(m.byStatus['draft'], 1);
    expect(m.byStatus['saved'], 1);
    expect(m.staleDrafts, 1);
    expect(m.untagged, 1);
    expect(m.versions, 3);
  });

  test(
      'recommendations name the summaries they are about and never change them',
      () {
    final d1 = KnowledgeStudio.create(
        id: 'd1',
        title: 'أ',
        markdown: 'x',
        folder: 'عام',
        now: DateTime.utc(2026, 1, 1));
    final d2 = {
      ...KnowledgeStudio.create(
          id: 'd2',
          title: 'ب',
          markdown: 'x',
          folder: 'عام',
          tags: ['رياضيات'],
          now: DateTime.utc(2026, 2, 25)),
      'status': 'saved'
    };
    final recs =
        FolderViews.recommendations([d1, d2], now: DateTime.utc(2026, 3, 1));
    expect(recs.map((r) => r.kind).toList(), ['stale_drafts', 'untagged']);
    expect(recs[0].ids, {'d1'});
    expect(recs[1].ids, {'d1'});
    expect(FolderViews.recommendations([d2], now: DateTime.utc(2026, 3, 1)),
        isEmpty);
  });
}
