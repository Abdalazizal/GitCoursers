import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_field_rules.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_required_condition.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_pack.dart';

void main() {
  const source = '{{a}} {{b}} {{c}} {{detail}}';
  const rules = [
    TemplateFieldRule('detail', 'text', true, [],
        visibleWhen: TemplateRequiredCondition('c', 'yes')),
    TemplateFieldRule('c', 'choice', false, ['yes', 'no'],
        visibleWhen: TemplateRequiredCondition('b', 'yes')),
    TemplateFieldRule('b', 'choice', false, ['yes', 'no'],
        visibleWhen: TemplateRequiredCondition('a', 'yes')),
    TemplateFieldRule('a', 'choice', false, ['yes', 'no'])
  ];
  test('cascade ordering and validation', () {
    expect(TemplateFieldRules.read(TemplateFieldRules.encode(rules), source),
        hasLength(4));
    expect(
        TemplateFieldRules.dependencyOrder(rules), ['a', 'b', 'c', 'detail']);
  });
  test('hidden stale values never reach downstream conditions or output', () {
    final values = {'a': 'no', 'b': 'yes', 'c': 'yes', 'detail': 'private'};
    final e = TemplateFieldRules.evaluate(rules, values);
    expect(e.hidden, {'b', 'c', 'detail'});
    expect(e.values, {'a': 'no'});
    expect(e.errors, isEmpty);
    expect(KnowledgeTemplates.fillForm(source, values, rules).text,
        isNot(contains('private')));
  });
  test('active required field is validated', () {
    final e = TemplateFieldRules.evaluate(
        rules, {'a': 'yes', 'b': 'yes', 'c': 'yes'});
    expect(e.required, {'detail'});
    expect(e.errors.keys, ['detail']);
  });
  test('circular mixed rules fail closed', () {
    const cyclic = [
      TemplateFieldRule('a', 'choice', false, ['yes'],
          visibleWhen: TemplateRequiredCondition('b', 'yes')),
      TemplateFieldRule('b', 'choice', false, ['yes'],
          requiredWhen: TemplateRequiredCondition('a', 'yes'))
    ];
    expect(
        () =>
            TemplateFieldRules.read(TemplateFieldRules.encode(cyclic), source),
        throwsFormatException);
  });
  test('pack v6 preserves cascade and rejects old format label', () {
    final row = KnowledgeTemplates.create(
        id: 't',
        title: 'قالب',
        markdown: source,
        fieldRules: rules,
        now: DateTime.utc(2026));
    final encoded = TemplatePack.fromLocal([row]).encode();
    expect(jsonDecode(encoded)['format'], TemplatePack.formatWithCascade);
    expect(TemplatePack.parse(utf8.encode(encoded)).entries.single.fieldRules,
        hasLength(4));
    final wrong = encoded.replaceFirst(
        TemplatePack.formatWithCascade, TemplatePack.formatWithVisibility);
    expect(() => TemplatePack.parse(utf8.encode(wrong)), throwsFormatException);
  });
}
