import 'template_required_condition.dart';
import 'template_dependency_graph.dart';

/// Portable field metadata, optional for legacy templates. Values entered into a
/// form are not part of this metadata and never stored in the template.
class TemplateFieldRule {
  const TemplateFieldRule(this.name, this.kind, this.isRequired, this.options,
      {this.requiredWhen, this.visibleWhen});
  final TemplateRequiredCondition? requiredWhen, visibleWhen;
  bool visibleFor(Map<String, String> values) =>
      visibleWhen?.matches(values) ?? true;
  bool requiredFor(Map<String, String> values) =>
      visibleFor(values) &&
      (isRequired || requiredWhen?.matches(values) == true);
  final String name, kind;
  final bool isRequired;
  final List<String> options;
  static const kinds = {
    'text': 'نص',
    'integer': 'عدد صحيح',
    'date': 'تاريخ',
    'choice': 'قائمة خيارات'
  };
  Map<String, dynamic> toJson() => {
        'name': name,
        'kind': kind,
        'required': isRequired,
        'options': List<String>.from(options),
        if (requiredWhen != null) 'requiredWhen': requiredWhen!.toJson(),
        if (visibleWhen != null) 'visibleWhen': visibleWhen!.toJson()
      };
  factory TemplateFieldRule.parse(Object? raw) {
    if (raw is! Map ||
        (raw.length < 4 || raw.length > 6) ||
        raw.keys.any((k) => !const {
              'name',
              'kind',
              'required',
              'options',
              'requiredWhen',
              'visibleWhen'
            }.contains(k)) ||
        raw['name'] is! String ||
        !kinds.containsKey(raw['kind']) ||
        raw['required'] is! bool ||
        raw['options'] is! List) {
      throw const FormatException('تعريف حقل غير صالح.');
    }
    final name = raw['name'] as String,
        kind = raw['kind'] as String,
        values = raw['options'] as List;
    if (name.isEmpty ||
        name.length > 60 ||
        name.trim() != name ||
        name.contains(RegExp(r'[{}\n]')) ||
        values.length > 20 ||
        values.any((v) =>
            v is! String ||
            v.isEmpty ||
            v.length > 60 ||
            v.trim() != v ||
            v.contains(RegExp(r'[{}\r\n]'))) ||
        values.toSet().length != values.length ||
        (kind == 'choice') != values.isNotEmpty) {
      throw const FormatException('نوع الحقل أو خياراته غير صالحة.');
    }
    final condition = raw.containsKey('requiredWhen')
        ? TemplateRequiredCondition.parse(raw['requiredWhen'])
        : null;
    final visibility = raw.containsKey('visibleWhen')
        ? TemplateRequiredCondition.parse(raw['visibleWhen'])
        : null;
    if ((condition != null &&
            (raw['required'] == true ||
                condition.atoms.any((t) => t.field == name))) ||
        visibility?.atoms.any((t) => t.field == name) == true) {
      throw const FormatException('شرط إلزامية متعارض.');
    }
    return TemplateFieldRule(name, kind, raw['required'] as bool,
        List.unmodifiable(values.cast<String>()),
        requiredWhen: condition, visibleWhen: visibility);
  }
  String? error(String value, {Map<String, String> values = const {}}) {
    if (!visibleFor(values)) return null;
    final v = value.trim();
    if (v.isEmpty) return requiredFor(values) ? 'هذا الحقل إلزامي.' : null;
    if (v.length > 200 || v.contains(RegExp(r'[{}\r\n]'))) {
      return 'القيمة تتجاوز الحدود أو تحتوي رموزًا غير مدعومة.';
    }
    switch (kind) {
      case 'integer':
        return RegExp(r'^-?(0|[1-9][0-9]{0,14})$').hasMatch(v)
            ? null
            : 'أدخل عددًا صحيحًا حتى 15 رقمًا (0–9).';
      case 'date':
        final m = RegExp(r'^([0-9]{4})-([0-9]{2})-([0-9]{2})$').firstMatch(v);
        if (m == null) return 'استخدم YYYY-MM-DD.';
        final y = int.parse(m[1]!), mo = int.parse(m[2]!), d = int.parse(m[3]!);
        final date = DateTime.utc(y, mo, d);
        return y >= 1 && date.year == y && date.month == mo && date.day == d
            ? null
            : 'التاريخ غير صالح.';
      case 'choice':
        return options.contains(v) ? null : 'اختر قيمة من القائمة.';
      default:
        return null;
    }
  }
}

class TemplateFieldRules {
  static List<String> names(String markdown) =>
      RegExp(r'\{\{([^{}\n]{1,60})\}\}')
          .allMatches(markdown)
          .map((m) => m.group(1)!.trim())
          .where((n) => n.isNotEmpty)
          .toSet()
          .toList();
  static List<TemplateFieldRule> read(Object? raw, String markdown) {
    if (raw == null) return const [];
    if (raw is! List || raw.length > 100) {
      throw const FormatException('عدد قواعد الحقول غير صالح.');
    }
    final available = names(markdown).toSet(),
        seen = <String>{},
        rules = <TemplateFieldRule>[];
    for (final item in raw) {
      final rule = TemplateFieldRule.parse(item);
      if (!available.contains(rule.name) || !seen.add(rule.name)) {
        throw const FormatException('تعريف حقل مكرر أو غير موجود في القالب.');
      }
      rules.add(rule);
    }
    final byName = {for (final r in rules) r.name: r};
    for (final r in rules) {
      for (final c in [r.requiredWhen, r.visibleWhen]) {
        if (c == null) continue;
        for (final term in c.atoms) {
          final source = byName[term.field];
          if (source == null ||
              source.kind != 'choice' ||
              !source.options.contains(term.equals)) {
            throw const FormatException(
                'الشروط تحتاج حقل خيارات وقيمة موجودة.');
          }
        }
      }
    }
    dependencyOrder(rules);
    return List.unmodifiable(rules);
  }

  static List<Map<String, dynamic>> encode(Iterable<TemplateFieldRule> rules) {
    final sorted = rules.toList()..sort((a, b) => a.name.compareTo(b.name));
    return sorted.map((r) => r.toJson()).toList();
  }

  static Map<String, Set<String>> dependencies(
          Iterable<TemplateFieldRule> rules) =>
      {
        for (final r in rules)
          r.name: {
            for (final c in [r.requiredWhen, r.visibleWhen])
              if (c != null)
                for (final t in c.atoms) t.field
          }
      };
  static List<String> dependencyOrder(Iterable<TemplateFieldRule> rules) =>
      TemplateDependencyGraph.order(dependencies(rules));
  static bool hasCascade(Iterable<TemplateFieldRule> rules) {
    final edges = dependencies(rules);
    return edges.values
        .any((sources) => sources.any((s) => edges[s]?.isNotEmpty == true));
  }

  static ({
    Map<String, String> values,
    Set<String> hidden,
    Set<String> required,
    Map<String, String> errors
  }) evaluate(Iterable<TemplateFieldRule> rules, Map<String, String> values) {
    final byName = {for (final r in rules) r.name: r},
        effective = Map<String, String>.of(values),
        hidden = <String>{},
        required = <String>{},
        errors = <String, String>{};
    for (final name in dependencyOrder(rules)) {
      final rule = byName[name]!;
      if (!rule.visibleFor(effective)) {
        effective.remove(name);
        hidden.add(name);
        continue;
      }
      if (rule.requiredFor(effective)) required.add(name);
      final error = rule.error(effective[name] ?? '', values: effective);
      if (error != null) errors[name] = error;
    }
    return (
      values: Map.unmodifiable(effective),
      hidden: Set.unmodifiable(hidden),
      required: Set.unmodifiable(required),
      errors: Map.unmodifiable(errors)
    );
  }

  static Set<String> hidden(
          Iterable<TemplateFieldRule> rules, Map<String, String> values) =>
      evaluate(rules, values).hidden;
  static Map<String, String> visibleValues(
          Iterable<TemplateFieldRule> rules, Map<String, String> values) =>
      evaluate(rules, values).values;
  static Map<String, String> errors(
          Iterable<TemplateFieldRule> rules, Map<String, String> values) =>
      evaluate(rules, values).errors;
}
