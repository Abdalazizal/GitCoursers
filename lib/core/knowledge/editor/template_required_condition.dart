/// Bounded equality expressions. Choice sources may form bounded acyclic dependencies.
class TemplateRequiredCondition {
  const TemplateRequiredCondition(this.field, this.equals)
      : mode = null,
        terms = const [];
  TemplateRequiredCondition._(this.mode, List<TemplateRequiredCondition> items)
      : field = items.first.field,
        equals = items.first.equals,
        terms = List.unmodifiable(items);
  static const maxDepth = 3, maxTerms = 5, maxAtoms = 12;
  final String field, equals;
  final String? mode;
  final List<TemplateRequiredCondition> terms;
  bool get composite => mode != null;
  bool get nested => composite && terms.any((t) => t.composite);
  List<TemplateRequiredCondition> get atoms =>
      composite ? terms.expand((t) => t.atoms).toList(growable: false) : [this];
  Map<String, dynamic> toJson() => composite
      ? {'mode': mode, 'terms': terms.map((t) => t.toJson()).toList()}
      : {'field': field, 'equals': equals};
  static bool _valid(String v) =>
      v.isNotEmpty &&
      v.length <= 60 &&
      v.trim() == v &&
      !v.contains(RegExp(r'[{}\r\n]'));
  factory TemplateRequiredCondition.parse(Object? raw) {
    final seen = <String>{};
    TemplateRequiredCondition visit(Object? item, int depth) {
      if (item is! Map || item.length != 2) {
        throw const FormatException('شرط غير صالح.');
      }
      if (item.containsKey('mode')) {
        if (depth >= maxDepth ||
            !const ['all', 'any'].contains(item['mode']) ||
            item['terms'] is! List) {
          throw const FormatException(
              'مجموعة شروط غير صالحة أو متداخلة أكثر من الحد.');
        }
        final list = item['terms'] as List;
        if (list.length < 2 || list.length > maxTerms) {
          throw const FormatException('اختر شرطين إلى خمسة شروط لكل مجموعة.');
        }
        return TemplateRequiredCondition._(item['mode'] as String,
            list.map((t) => visit(t, depth + 1)).toList());
      }
      if (item['field'] is! String || item['equals'] is! String) {
        throw const FormatException('شرط غير صالح.');
      }
      final field = item['field'] as String, value = item['equals'] as String;
      if (!_valid(field) ||
          !_valid(value) ||
          seen.length >= maxAtoms ||
          !seen.add(field)) {
        throw const FormatException(
            'قيمة غير صالحة أو حقل محفز مكرر أو تجاوز الحد.');
      }
      return TemplateRequiredCondition(field, value);
    }

    return visit(raw, 0);
  }
  static TemplateRequiredCondition group(
          String mode, List<TemplateRequiredCondition> children) =>
      TemplateRequiredCondition.parse(
          {'mode': mode, 'terms': children.map((t) => t.toJson()).toList()});
  bool matches(Map<String, String> values) => mode == 'all'
      ? terms.every((t) => t.matches(values))
      : mode == 'any'
          ? terms.any((t) => t.matches(values))
          : values[field]?.trim() == equals;
}
