import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_required_condition.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_field_rules.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_pack.dart';

void main() {
  const terms = [
    {'field': 'نوع', 'equals': 'ب'},
    {'field': 'حالة', 'equals': 'د'}
  ];
  TemplateRequiredCondition condition(String mode) =>
      TemplateRequiredCondition.parse({'mode': mode, 'terms': terms});
  test('all requires every choice', () {
    final c = condition('all');
    expect(c.matches({'نوع': 'ب'}), false);
    expect(c.matches({'نوع': 'ب', 'حالة': 'د'}), true);
  });
  test('any requires one choice', () {
    final c = condition('any');
    expect(c.matches({'حالة': 'د'}), true);
    expect(c.matches({'نوع': 'أ'}), false);
  });
  test('duplicate and nested triggers rejected', () {
    expect(
        () => TemplateRequiredCondition.parse({
              'mode': 'all',
              'terms': [terms.first, terms.first]
            }),
        throwsFormatException);
    expect(
        () => TemplateRequiredCondition.parse({
              'mode': 'all',
              'terms': [
                terms.first,
                {'mode': 'any', 'terms': terms}
              ]
            }),
        throwsFormatException);
  });
  test('v4 preserves compound rules', () {
    final c = condition('all');
    const source = '{{نوع}} {{حالة}} {{سبب}}';
    final rules = [
      const TemplateFieldRule('نوع', 'choice', true, ['أ', 'ب']),
      const TemplateFieldRule('حالة', 'choice', false, ['ج', 'د']),
      TemplateFieldRule('سبب', 'text', false, [], requiredWhen: c)
    ];
    final row = KnowledgeTemplates.create(
        id: 't',
        title: 'قالب',
        markdown: source,
        fieldRules: rules,
        now: DateTime.utc(2026));
    final pack = TemplatePack.fromLocal([row]);
    expect(jsonDecode(pack.encode())['format'], TemplatePack.formatWithGroups);
    final decoded = TemplatePack.parse(utf8.encode(pack.encode()));
    expect(
        decoded.entries.single.fieldRules
            .firstWhere((r) => r.name == 'سبب')
            .requiredWhen!
            .toJson(),
        c.toJson());
  });
}
