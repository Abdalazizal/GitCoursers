import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_field_rules.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_required_condition.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_pack.dart';

void main() {
  const source = '{{نوع}} {{سبب}}',
      trigger = TemplateFieldRule('نوع', 'choice', true, ['أ', 'ب']),
      dependent = TemplateFieldRule('سبب', 'text', false, [],
          requiredWhen: TemplateRequiredCondition('نوع', 'ب'));
  const rules = [trigger, dependent];
  test('conditional requirement follows live choice', () {
    expect(TemplateFieldRules.errors(rules, {'نوع': 'أ'}), isEmpty);
    expect(TemplateFieldRules.errors(rules, {'نوع': 'ب'}).keys, ['سبب']);
    expect(TemplateFieldRules.errors(rules, {'نوع': 'ب', 'سبب': 'سبب واضح'}),
        isEmpty);
  });
  test('orphaned option or source fails closed', () {
    expect(() => TemplateFieldRules.read([dependent.toJson()], source),
        throwsFormatException);
    expect(
        () => TemplateFieldRules.read([
              const TemplateFieldRule('نوع', 'choice', true, ['أ']).toJson(),
              dependent.toJson()
            ], source),
        throwsFormatException);
  });
  test('v3 portable pack preserves condition', () {
    final row = KnowledgeTemplates.create(
        id: 't',
        title: 'نموذج',
        markdown: source,
        fieldRules: rules,
        now: DateTime.utc(2026));
    final pack = TemplatePack.fromLocal([row]);
    expect(
        jsonDecode(pack.encode())['format'], TemplatePack.formatWithConditions);
    final round = TemplatePack.parse(utf8.encode(pack.encode()));
    expect(
        round.entries.single.fieldRules
            .firstWhere((r) => r.name == 'سبب')
            .requiredWhen!
            .equals,
        'ب');
  });
}
