import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/markdown_preview.dart';

void main() {
  test(
      'the built-in set holds the four specified templates and the code template',
      () {
    expect(KnowledgeTemplates.builtIns.keys.toList(),
        ['محاضرة', 'مادة', 'مقارنة', 'بحث', 'كود']);
  });

  test(
      'placeholders are listed once each, in order of appearance, with spaces trimmed',
      () {
    expect(
        KnowledgeTemplates.placeholders('# {{عنوان}}\n{{عنوان}} و{{ الثاني }}'),
        ['عنوان', 'الثاني']);
    expect(KnowledgeTemplates.placeholders('نص بلا حقول'), isEmpty);
    expect(KnowledgeTemplates.placeholders('{{}}'), isEmpty);
  });

  test('fill replaces the values given and reports the placeholders left empty',
      () {
    final r = KnowledgeTemplates.fill(
        'مرحبا {{اسم}} و{{بلد}}', {'اسم': 'أحمد', 'بلد': '  '});
    expect(r.text, 'مرحبا أحمد و{{بلد}}');
    expect(r.missing, ['بلد']);
  });

  test('a value loses its braces and line breaks before it is used', () {
    final r = KnowledgeTemplates.fill('{{x}}', {'x': 'a{{b}}\nc'});
    expect(r.text, 'ab c');
    expect(r.missing, isEmpty);
  });

  test('a value is cut to 200 characters', () {
    final r = KnowledgeTemplates.fill('{{x}}', {'x': 'a' * 250});
    expect(r.text.length, 200);
  });

  test('a value that names another placeholder is not expanded again', () {
    // Braces are stripped from the value of a ("{{b}}" becomes "b"); it is inserted once and not re-read.
    final r = KnowledgeTemplates.fill('{{a}} {{b}}', {'a': '{{b}}', 'b': 'ب'});
    expect(r.text, 'b ب');
    expect(r.missing, isEmpty);
  });

  test('applying a template to an empty summary gives just the template', () {
    expect(KnowledgeTemplates.applyTo('', 'قالب'), 'قالب');
    expect(KnowledgeTemplates.applyTo('   ', 'قالب'), 'قالب');
  });

  test('applying a template to a summary keeps the whole existing text', () {
    final applied = KnowledgeTemplates.applyTo('نص قديم', 'قالب');
    expect(applied, 'قالب\n\n---\n\n## المحتوى السابق\n\nنص قديم');
    expect(applied.contains('نص قديم'), isTrue);
  });

  test(
      'search ignores Arabic diacritics and alef/ya/ta-marbuta spelling differences',
      () {
    final row = KnowledgeTemplates.create(
        id: 'a',
        title: 'مُقارَنة الإنشاء',
        markdown: 'نص',
        now: DateTime.utc(2026, 1, 1));
    expect(KnowledgeTemplates.filter([row], query: 'مقارنه الانشاء').length, 1);
    expect(KnowledgeTemplates.filter([row], query: 'مقارنة').length, 1);
    expect(
        KnowledgeTemplates.filter([row], query: 'غير موجود').isEmpty, isTrue);
  });

  test('empty search returns every active template, newest first', () {
    final older = KnowledgeTemplates.create(
        id: 'o', title: 'أ', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    final newer = KnowledgeTemplates.create(
        id: 'n', title: 'ب', markdown: 'y', now: DateTime.utc(2026, 2, 1));
    final found = KnowledgeTemplates.filter([older, newer]);
    expect(found.map((r) => r['id']).toList(), ['n', 'o']);
  });

  test('a copy gets a new id, the "نسخة من" title, the same body and version 1',
      () {
    final old = KnowledgeTemplates.create(
        id: 'o',
        title: 'بحث',
        markdown: '## س',
        description: 'وصف',
        now: DateTime.utc(2026, 1, 1));
    final copy = KnowledgeTemplates.duplicate(old,
        id: 'c', now: DateTime.utc(2026, 3, 1));
    expect(copy['id'], 'c');
    expect(copy['title'], 'نسخة من بحث');
    expect(copy['markdown'], '## س');
    expect(copy['description'], 'وصف');
    expect(copy['version'], 1);
    expect(copy['archived'], false);
    expect(copy['createdAt'], isNot(old['createdAt']));
  });

  test('a copy of a long title is cut to 120 characters and still valid', () {
    final old = KnowledgeTemplates.create(
        id: 'o',
        title: 'ع' * 120,
        markdown: 'x',
        now: DateTime.utc(2026, 1, 1));
    final copy = KnowledgeTemplates.duplicate(old,
        id: 'c', now: DateTime.utc(2026, 1, 2));
    expect((copy['title'] as String).length, lessThanOrEqualTo(120));
    expect(KnowledgeTemplates.validate([copy]), isEmpty);
  });

  test(
      'a name that differs only by diacritics or spelling variants is a conflict',
      () {
    final rows = [
      KnowledgeTemplates.create(
          id: 'a',
          title: 'قالب بحث',
          markdown: 'x',
          now: DateTime.utc(2026, 1, 1))
    ];
    expect(KnowledgeTemplates.titleConflict(rows, 'قالب  بُحث'), isNotNull);
    expect(KnowledgeTemplates.titleConflict(rows, 'قالب بحث', exceptId: 'a'),
        isNull);
    expect(KnowledgeTemplates.titleConflict(rows, 'قالب مختلف'), isNull);
    expect(KnowledgeTemplates.titleConflict(rows, '   '), isNull);
  });

  test(
      'a preview block for a table pads short rows (the preview reads the same rows the parser gives)',
      () {
    final blocks = MarkdownPreview.parse('| أ | ب |\n| --- | --- |\n| 1 |');
    final table = blocks.firstWhere((b) => b.kind == 'table');
    expect(table.rows, [
      ['أ', 'ب'],
      ['1']
    ]);
  });

  test(
      'a new template is normal priority and its change log starts with one create entry',
      () {
    final row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    expect(row['priority'], 'normal');
    final log = row['changeLog'] as List;
    expect(log.length, 1);
    expect((log.first as Map)['action'], 'create');
    expect((log.first as Map)['by'], KnowledgeTemplates.localEditor);
  });

  test(
      'an edit records its reason trimmed and cut to 200 characters, and bumps the version',
      () {
    final old = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    final edited = KnowledgeTemplates.update(old,
        title: 'درس',
        markdown: 'y',
        description: '',
        priority: 'high',
        reason: '  ${'س' * 250}  ',
        now: DateTime.utc(2026, 1, 2));
    expect(edited['version'], 2);
    expect(edited['priority'], 'high');
    final last = (edited['changeLog'] as List).last as Map;
    expect(last['action'], 'edit');
    expect((last['reason'] as String).length, 200);
    expect(KnowledgeTemplates.validate([edited]), isEmpty);
  });

  test('an edit without a priority keeps the old one', () {
    final old = KnowledgeTemplates.create(
        id: 'a',
        title: 'درس',
        markdown: 'x',
        priority: 'low',
        now: DateTime.utc(2026, 1, 1));
    final edited = KnowledgeTemplates.update(old,
        title: 'درس',
        markdown: 'x',
        description: '',
        now: DateTime.utc(2026, 1, 2));
    expect(edited['priority'], 'low');
  });

  test('archive and restore are logged and do not change the version', () {
    final row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    final archived = KnowledgeTemplates.setArchived(row, true,
        now: DateTime.utc(2026, 1, 2));
    final restored = KnowledgeTemplates.setArchived(archived, false,
        now: DateTime.utc(2026, 1, 3));
    final actions = (restored['changeLog'] as List)
        .map((e) => (e as Map)['action'])
        .toList();
    expect(actions, ['create', 'archive', 'restore']);
    expect(restored['version'], 1);
    expect(restored['archived'], false);
  });

  test('the change log keeps only the newest 20 entries', () {
    var row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    for (var i = 1; i <= 25; i++) {
      row = KnowledgeTemplates.setArchived(row, i.isOdd,
          now: DateTime.utc(2026, 1, 1, i));
    }
    final log = row['changeLog'] as List;
    expect(log.length, 20);
    expect((log.last as Map)['at'],
        DateTime.utc(2026, 1, 1, 25).toIso8601String());
    expect(KnowledgeTemplates.validate([row]), isEmpty);
  });

  test('a priority change is logged and an unknown priority is refused', () {
    final row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    final changed = KnowledgeTemplates.setPriority(row, 'high',
        now: DateTime.utc(2026, 1, 2));
    expect(changed['priority'], 'high');
    expect(((changed['changeLog'] as List).last as Map)['action'], 'priority');
    expect(() => KnowledgeTemplates.setPriority(row, 'urgent'),
        throwsFormatException);
  });

  test('validate refuses an unknown priority or a damaged change log', () {
    final row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    expect(
        KnowledgeTemplates.validate([
          {...row, 'priority': 'urgent'}
        ]),
        isNotEmpty);
    expect(
        KnowledgeTemplates.validate([
          {...row, 'changeLog': 'نص'}
        ]),
        isNotEmpty);
    expect(
        KnowledgeTemplates.validate([
          {
            ...row,
            'changeLog': [
              {'at': 1}
            ]
          }
        ]),
        isNotEmpty);
    expect(
        KnowledgeTemplates.validate([
          {...row, 'priority': null}
        ]),
        isEmpty);
    expect(
        KnowledgeTemplates.validate([
          {...row, 'changeLog': null}
        ]),
        isEmpty);
  });

  test(
      'templates are sorted by priority first (high, normal, low), then by recency',
      () {
    final low = KnowledgeTemplates.create(
        id: 'low',
        title: 'ل',
        markdown: 'x',
        priority: 'low',
        now: DateTime.utc(2026, 3, 1));
    final normal = KnowledgeTemplates.create(
        id: 'normal', title: 'ن', markdown: 'x', now: DateTime.utc(2026, 2, 1));
    final high = KnowledgeTemplates.create(
        id: 'high',
        title: 'ع',
        markdown: 'x',
        priority: 'high',
        now: DateTime.utc(2026, 1, 1));
    final ids = KnowledgeTemplates.filter([low, normal, high])
        .map((r) => r['id'])
        .toList();
    expect(ids, ['high', 'normal', 'low']);
  });

  test(
      'a missing or damaged view preference falls back to list, comfortable, all fields in order',
      () {
    for (final raw in [null, '', '{bad', '[1,2]']) {
      final view = KnowledgeTemplates.readView(raw);
      expect(view['layout'], 'list');
      expect(view['density'], 'comfortable');
      expect(view['fields'], ['description', 'priority', 'version']);
    }
  });

  test(
      'unknown layout and density fall back, and unknown or repeated fields are dropped',
      () {
    final view = KnowledgeTemplates.readView(
        '{"layout":"grid","density":"huge","fields":["version","bogus","version","description"]}');
    expect(view['layout'], 'list');
    expect(view['density'], 'comfortable');
    expect(view['fields'], ['version', 'description']);
  });

  test('an older preference with only showDetails is still read', () {
    expect(
        KnowledgeTemplates.readView(
            '{"layout":"cards","showDetails":false}')['fields'],
        ['priority', 'version']);
    expect(KnowledgeTemplates.readView('{"showDetails":true}')['fields'],
        ['description', 'priority', 'version']);
  });

  test('a saved preference keeps its layout, density and field order', () {
    final raw = KnowledgeTemplates.encodeView(
        'cards', 'compact', ['version', 'description', 'bogus']);
    final view = KnowledgeTemplates.readView(raw);
    expect(view['layout'], 'cards');
    expect(view['density'], 'compact');
    expect(view['fields'], ['version', 'description']);
  });

  test(
      'a new template gets the default icon and colour, and an edit can change them',
      () {
    final row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    expect(row['icon'], 'dashboard');
    expect(row['color'], 'default');
    final edited = KnowledgeTemplates.update(row,
        title: 'درس',
        markdown: 'x',
        description: '',
        icon: 'star',
        color: 'teal',
        now: DateTime.utc(2026, 1, 2));
    expect(edited['icon'], 'star');
    expect(edited['color'], 'teal');
    expect(KnowledgeTemplates.validate([edited]), isEmpty);
  });

  test('validate refuses an unknown icon or colour', () {
    final row = KnowledgeTemplates.create(
        id: 'a', title: 'درس', markdown: 'x', now: DateTime.utc(2026, 1, 1));
    expect(
        KnowledgeTemplates.validate([
          {...row, 'icon': 'skull'}
        ]),
        isNotEmpty);
    expect(
        KnowledgeTemplates.validate([
          {...row, 'color': 'neon'}
        ]),
        isNotEmpty);
    expect(
        KnowledgeTemplates.validate([
          {...row, 'icon': null, 'color': null}
        ]),
        isEmpty);
  });
}
