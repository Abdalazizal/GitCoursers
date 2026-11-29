import 'template_bulk_fields.dart';
import 'template_field_rules.dart';
import 'template_required_condition.dart';

/// Rewrite source placeholders and all rule references together. Swaps are
/// simultaneous; failed validation leaves both the original and rules intact.
class TemplateRuleRename {
  const TemplateRuleRename._(this.markdown, this.rules);
  final String markdown;
  final List<TemplateFieldRule> rules;
  static TemplateRequiredCondition? condition(
      TemplateRequiredCondition? c, Map<String, String> changes) {
    if (c == null) return null;
    if (!c.composite) {
      return TemplateRequiredCondition(changes[c.field] ?? c.field, c.equals);
    }
    return TemplateRequiredCondition.group(
        c.mode!, c.terms.map((t) => condition(t, changes)!).toList());
  }

  factory TemplateRuleRename.plan(
      String source, List<TemplateFieldRule> rules, Map<String, String> changes,
      {required int limit}) {
    TemplateFieldRules.read(TemplateFieldRules.encode(rules), source);
    final names = TemplateBulkFields.validate(source, changes),
        markdown = TemplateBulkFields.rename(source, names, limit: limit);
    final updated = rules
        .map((r) => TemplateFieldRule(
            names[r.name] ?? r.name, r.kind, r.isRequired, r.options,
            requiredWhen: condition(r.requiredWhen, names),
            visibleWhen: condition(r.visibleWhen, names)))
        .toList();
    return TemplateRuleRename._(markdown,
        TemplateFieldRules.read(TemplateFieldRules.encode(updated), markdown));
  }
}
