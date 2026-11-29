import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_field_rules.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_pack.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_import_plan.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_library_query.dart';

void main() {
  const source = '{{اسم}} {{عدد}} {{تاريخ}} {{خيار}} {{اسم}}';
  const rules = [
    TemplateFieldRule('اسم', 'text', true, []),
    TemplateFieldRule('عدد', 'integer', true, []),
    TemplateFieldRule('تاريخ', 'date', false, []),
    TemplateFieldRule('خيار', 'choice', true, ['أ', 'ب'])
  ];
  final time = DateTime.utc(2026, 11, 27);
  Map<String, dynamic> row() => KnowledgeTemplates.create(
      id: 't', title: 'نموذج', markdown: source, fieldRules: rules, now: time);
  test('unique placeholders and typed required values', () {
    expect(TemplateFieldRules.names(source), ['اسم', 'عدد', 'تاريخ', 'خيار']);
    expect(TemplateFieldRules.errors(rules, {}).length, 3);
    expect(
        TemplateFieldRules.errors(
            rules, {'اسم': 'أ', 'عدد': '-10', 'خيار': 'ب'}),
        isEmpty);
  });
  test('integer and Gregorian date validation', () {
    expect(rules[1].error('1.5'), isNotNull);
    expect(rules[1].error('1234567890123456'), isNotNull);
    expect(rules[2].error('2024-02-29'), isNull);
    expect(rules[2].error('2026-02-29'), isNotNull);
    expect(rules[2].error('0000-01-01'), isNotNull);
  });
  test('choice validation and rule parser rejects orphan and duplicates', () {
    expect(rules[3].error('ج'), isNotNull);
    expect(
        () => TemplateFieldRules.read(
            [rules[0].toJson(), rules[0].toJson()], source),
        throwsFormatException);
    expect(() => TemplateFieldRules.read([rules[0].toJson()], '{{آخر}}'),
        throwsFormatException);
  });
  test('metadata survives duplicate and explicit removal', () {
    final old = row(),
        copy = KnowledgeTemplates.duplicate(old, id: 'copy', now: time);
    expect(copy['fieldRules'], old['fieldRules']);
    expect(
        () => KnowledgeTemplates.update(old,
            title: 'نموذج', markdown: 'بدون حقول', description: '', now: time),
        throwsFormatException);
    final updated = KnowledgeTemplates.update(old,
        title: 'نموذج',
        markdown: 'بدون حقول',
        description: '',
        fieldRules: [],
        now: time);
    expect(updated.containsKey('fieldRules'), false);
  });
  test('v2 pack and import preserve rules without source identity', () {
    final pack = TemplatePack.fromLocal([row()]);
    expect(jsonDecode(pack.encode())['format'], TemplatePack.formatWithRules);
    final parsed = TemplatePack.parse(utf8.encode(pack.encode()));
    final plan = TemplateImportPlan.build(
        pack: parsed, local: [], selected: {0}, now: time);
    expect(plan.next.single['fieldRules'], row()['fieldRules']);
    expect(plan.next.single['id'], isNot('t'));
  });
  test('legacy pack stays version one', () {
    final legacy = KnowledgeTemplates.create(
        id: 'a', title: 'قديم', markdown: 'نص', now: time);
    expect(jsonDecode(TemplatePack.fromLocal([legacy]).encode())['format'],
        TemplatePack.format);
  });
  test('library filters typed and required fields', () {
    final legacy = KnowledgeTemplates.create(
        id: 'a', title: 'قديم', markdown: 'نص', now: time);
    expect(
        const TemplateLibraryQuery(fieldKind: 'choice')
            .apply([row(), legacy]).single['id'],
        't');
    expect(
        const TemplateLibraryQuery(fieldKind: 'required')
            .apply([row(), legacy]).single['id'],
        't');
    expect(
        const TemplateLibraryQuery(fieldKind: 'none')
            .apply([row(), legacy]).single['id'],
        'a');
  });
}
