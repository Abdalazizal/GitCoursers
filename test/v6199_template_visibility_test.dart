import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_required_condition.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_field_rules.dart';
import 'package:smart_horizons_academy/core/knowledge/editor/template_rule_rename.dart';
import 'package:smart_horizons_academy/core/knowledge/knowledge_templates.dart';
import 'package:smart_horizons_academy/core/knowledge/portable_templates/template_pack.dart';

void main() {
  const source = '{{a}} {{b}} {{c}} {{detail}}';
  final condition = TemplateRequiredCondition.group('all', [
    const TemplateRequiredCondition('a', 'yes'),
    TemplateRequiredCondition.group('any', [
      const TemplateRequiredCondition('b', 'yes'),
      const TemplateRequiredCondition('c', 'yes')
    ])
  ]);
  final rules = [
    for (final name in ['a', 'b', 'c'])
      TemplateFieldRule(name, 'choice', false, const ['yes', 'no']),
    TemplateFieldRule('detail', 'text', true, const [], visibleWhen: condition)
  ];
  test('nested expression matches only the selected path', () {
    expect(condition.matches({'a': 'yes', 'c': 'yes'}), isTrue);
    expect(condition.matches({'a': 'no', 'b': 'yes'}), isFalse);
  });
  test('hidden required field neither validates nor renders its stale value',
      () {
    final values = {'a': 'no', 'b': 'yes', 'detail': 'private'};
    expect(TemplateFieldRules.errors(rules, values), isEmpty);
    expect(
        TemplateFieldRules.visibleValues(rules, values).containsKey('detail'),
        isFalse);
    final rendered = KnowledgeTemplates.fillForm(source, values, rules);
    expect(rendered.text, isNot(contains('private')));
    expect(rendered.missing, isNot(contains('detail')));
  });
  test('visible required field is validated', () {
    expect(
        TemplateFieldRules.errors(rules, {'a': 'yes', 'b': 'yes'})
            .containsKey('detail'),
        isTrue);
  });
  test('rename swaps independent names and source conditions together', () {
    final plan = TemplateRuleRename.plan(source, rules, {'a': 'b', 'b': 'a'},
        limit: 1000);
    expect(plan.markdown, '{{b}} {{a}} {{c}} {{detail}}');
    final c = plan.rules.firstWhere((r) => r.name == 'detail').visibleWhen!;
    expect(c.matches({'b': 'yes', 'a': 'yes'}), isTrue);
    expect(c.matches({'a': 'yes', 'b': 'no'}), isFalse);
  });
  test('v5 round trip preserves nested visibility', () {
    final row = KnowledgeTemplates.create(
        id: 't',
        title: 'قالب',
        markdown: source,
        fieldRules: rules,
        now: DateTime.utc(2026));
    final encoded = TemplatePack.fromLocal([row]).encode();
    expect(jsonDecode(encoded)['format'], TemplatePack.formatWithVisibility);
    final pack = TemplatePack.parse(utf8.encode(encoded));
    expect(
        pack.entries.single.fieldRules
            .firstWhere((r) => r.name == 'detail')
            .visibleWhen!
            .toJson(),
        condition.toJson());
  });
}
