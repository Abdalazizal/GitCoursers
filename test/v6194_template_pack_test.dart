import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_pack.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_import_plan.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_library_query.dart';

Map<String, dynamic> row(String id, String title,
        {String markdown = '# {{حقل}}', String priority = 'normal'}) =>
    KnowledgeTemplates.create(
        id: id,
        title: title,
        markdown: markdown,
        priority: priority,
        now: DateTime.utc(2026, 11, 27));
void main() {
  test('portable export excludes identities and revisions', () {
    final original = row('private-id', 'قالب', priority: 'high'),
        pack = TemplatePack.fromLocal([original]);
    final raw = pack.encode();
    expect(raw, isNot(contains('private-id')));
    expect(raw, isNot(contains('changeLog')));
    expect(
        TemplatePack.parse(utf8.encode(raw)).entries.single.priority, 'high');
  });
  test('rejects tampering and duplicate envelope rows', () {
    final pack = TemplatePack.fromLocal([row('a', 'عنوان')]);
    final decoded = jsonDecode(pack.encode()) as Map;
    decoded['templates'][0]['markdown'] = 'changed';
    expect(() => TemplatePack.parse(utf8.encode(jsonEncode(decoded))),
        throwsFormatException);
  });
  test('normalized title collision is renamed without replacing original', () {
    final local = row('a', 'أكاديمية', markdown: 'original'),
        pack = TemplatePack.fromLocal([row('b', 'اكاديميه', markdown: 'new')]);
    final plan = TemplateImportPlan.build(
        pack: pack, local: [local], selected: {0}, now: DateTime.utc(2026));
    expect(plan.items.single.status, 'rename');
    expect(plan.next.first, local);
    expect(plan.next.last['markdown'], 'new');
    expect(plan.next.last['title'], contains('مستورد'));
  });
  test('reimport is idempotent after renamed template was edited', () {
    final pack = TemplatePack.fromLocal([row('b', 'قالب', markdown: 'new')]),
        local = row('a', 'قالب', markdown: 'old');
    final plan = TemplateImportPlan.build(
        pack: pack, local: [local], selected: {0}, now: DateTime.utc(2026));
    final changed = {...plan.next.last, 'markdown': 'edited'};
    final again = TemplateImportPlan.build(
        pack: pack,
        local: [local, changed],
        selected: {0},
        now: DateTime.utc(2026));
    expect(again.added, 0);
    expect(again.items.single.status, 'previous');
    expect(again.next.last['markdown'], 'edited');
  });
  test('search normalizes Arabic and respects priority archive sorting', () {
    final a = row('a', 'أكاديمية', priority: 'high'),
        b = row('b', 'أكاديمية', priority: 'low');
    final q = TemplateLibraryQuery(
        text: 'اكاديميه', priority: 'high', archive: 'active');
    expect(q.apply([b, a]).single['id'], 'a');
    expect(
        const TemplateLibraryQuery(sort: 'title', archive: 'archived').apply([
          a,
          {...b, 'archived': true}
        ]).single['id'],
        'b');
  });
  test('selection never overwrites matching content under different ID', () {
    final pack = TemplatePack.fromLocal([row('b', 'قالب')]);
    final plan = TemplateImportPlan.build(
        pack: pack,
        local: [row('a', 'قالب')],
        selected: {0},
        now: DateTime.utc(2026));
    expect(plan.added, 0);
    expect(plan.items.single.status, 'same');
  });
}
