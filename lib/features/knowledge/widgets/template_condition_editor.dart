import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/template_field_rules.dart';
import '../../../core/knowledge/editor/template_required_condition.dart';
import 'knowledge_editor_design.dart';

/// Recursive editor for a bounded tree. Every edit replaces the whole tree, so
/// cancelling the parent dialog never mutates the saved rule.
class TemplateConditionEditor extends StatelessWidget {
  const TemplateConditionEditor(
      {super.key,
      required this.label,
      required this.value,
      required this.sources,
      required this.onChanged});
  final String label;
  final TemplateRequiredCondition? value;
  final List<TemplateFieldRule> sources;
  final ValueChanged<TemplateRequiredCondition?> onChanged;
  List<TemplateFieldRule> get unused => sources
      .where((s) => !(value?.atoms.any((a) => a.field == s.name) ?? false))
      .toList();
  TemplateRequiredCondition atom(TemplateFieldRule s) =>
      TemplateRequiredCondition(s.name, s.options.first);
  bool get canAdd =>
      unused.isNotEmpty &&
      (value?.atoms.length ?? 0) < TemplateRequiredCondition.maxAtoms;
  Widget node(BuildContext context, TemplateRequiredCondition c, int depth,
      String path, ValueChanged<TemplateRequiredCondition?> change) {
    final scheme = Theme.of(context).colorScheme;
    final children = c.terms;
    void replace(int index, TemplateRequiredCondition? next) {
      final updated = [...children];
      if (next == null) {
        updated.removeAt(index);
      } else {
        updated[index] = next;
      }
      change(updated.isEmpty
          ? null
          : updated.length == 1
              ? updated.single
              : TemplateRequiredCondition.group(c.mode!, updated));
    }

    final available = sources
        .where((s) => s.name == c.field || unused.any((u) => u.name == s.name))
        .toList();
    final options = sources
        .where((s) => s.name == c.field)
        .expand((s) => s.options)
        .toList();
    return Container(
        margin: const EdgeInsets.only(bottom: 6),
        padding: KnowledgeEditorDesign.padding(context, 8),
        decoration: BoxDecoration(
            color: depth.isEven ? scheme.surfaceContainerLow : scheme.surface,
            border: Border.all(color: scheme.outlineVariant),
            borderRadius: KnowledgeEditorDesign.radius(context, 12)),
        child:
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
                child: Text(
                    c.composite
                        ? 'مجموعة • المستوى ${depth + 1}'
                        : 'شرط مساواة',
                    style: Theme.of(context).textTheme.labelLarge)),
            IconButton(
                tooltip: 'إزالة الشرط أو المجموعة',
                onPressed: () => change(null),
                icon: const Icon(Icons.remove_circle_outline))
          ]),
          if (c.composite) ...[
            AcademyDropdownFormField<String>(
                isExpanded: true,
                key: ValueKey('$path:mode:${c.mode}'),
                initialValue: c.mode,
                decoration: const InputDecoration(labelText: 'طريقة المطابقة'),
                items: const [
                  DropdownMenuItem(
                      value: 'all', child: Text('كل الشروط (AND)')),
                  DropdownMenuItem(value: 'any', child: Text('أي شرط (OR)'))
                ],
                onChanged: (v) {
                  if (v != null) {
                    change(TemplateRequiredCondition.group(v, children));
                  }
                }),
            for (var i = 0; i < children.length; i++)
              node(context, children[i], depth + 1, '$path/$i',
                  (v) => replace(i, v)),
            OutlinedButton.icon(
                onPressed: canAdd &&
                        children.length < TemplateRequiredCondition.maxTerms
                    ? () => change(TemplateRequiredCondition.group(
                        c.mode!, [...children, atom(unused.first)]))
                    : null,
                icon: const Icon(Icons.add),
                label: const Text('إضافة شرط للمجموعة')),
          ] else ...[
            AcademyDropdownFormField<String>(
                key: ValueKey('$path:field:${c.field}'),
                initialValue:
                    available.any((s) => s.name == c.field) ? c.field : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'الحقل المحفز'),
                items: [
                  for (final s in available)
                    DropdownMenuItem(
                        value: s.name,
                        child: Text(s.name, overflow: TextOverflow.ellipsis))
                ],
                onChanged: (v) {
                  if (v != null) {
                    change(atom(sources.firstWhere((s) => s.name == v)));
                  }
                }),
            AcademyDropdownFormField<String>(
                key: ValueKey('$path:value:${c.field}:${c.equals}'),
                initialValue: options.contains(c.equals) ? c.equals : null,
                isExpanded: true,
                decoration: const InputDecoration(labelText: 'القيمة المحفزة'),
                items: [
                  for (final v in options)
                    DropdownMenuItem(
                        value: v,
                        child: Text(v, overflow: TextOverflow.ellipsis))
                ],
                onChanged: (v) {
                  if (v != null) change(TemplateRequiredCondition(c.field, v));
                }),
            if (depth < TemplateRequiredCondition.maxDepth)
              OutlinedButton.icon(
                  onPressed: canAdd
                      ? () => change(TemplateRequiredCondition.group(
                          'all', [c, atom(unused.first)]))
                      : null,
                  icon: const Icon(Icons.account_tree_outlined),
                  label: const Text('تحويل الشرط إلى مجموعة')),
          ],
        ]));
  }

  @override
  Widget build(BuildContext context) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Text(label, style: Theme.of(context).textTheme.titleMedium),
        Text(
            '${value?.atoms.length ?? 0} / ${TemplateRequiredCondition.maxAtoms} شرط • حتى 3 مستويات من المجموعات'),
        if (value != null)
          node(context, value!, 0, 'root', onChanged)
        else
          OutlinedButton.icon(
              onPressed:
                  sources.isEmpty ? null : () => onChanged(atom(sources.first)),
              icon: const Icon(Icons.add),
              label: const Text('إنشاء شرط')),
        if (sources.isEmpty)
          const Text('أضف أولًا حقل خيارات مستقلًا وغير مشروط.'),
      ]);
}
