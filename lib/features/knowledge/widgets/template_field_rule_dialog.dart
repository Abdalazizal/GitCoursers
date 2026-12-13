import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/template_field_rules.dart';
import '../../../core/knowledge/editor/template_required_condition.dart';
import 'template_condition_editor.dart';

class TemplateFieldRuleDialog extends StatefulWidget {
  const TemplateFieldRuleDialog(
      {super.key,
      required this.name,
      this.initial,
      this.otherRules = const []});
  final String name;
  final TemplateFieldRule? initial;
  final List<TemplateFieldRule> otherRules;
  @override
  State<TemplateFieldRuleDialog> createState() => _RuleState();
}

class _RuleState extends State<TemplateFieldRuleDialog> {
  late String kind = widget.initial?.kind ?? 'text';
  late bool requiredField = widget.initial?.isRequired ?? false;
  late TemplateRequiredCondition? requiredWhen = widget.initial?.requiredWhen,
      visibleWhen = widget.initial?.visibleWhen;
  late final options =
      TextEditingController(text: widget.initial?.options.join('\n') ?? '');
  String? error;
  List<TemplateFieldRule> get sources => widget.otherRules
      .where((r) =>
          r.name != widget.name && r.kind == 'choice' && r.options.isNotEmpty)
      .toList();
  @override
  void dispose() {
    options.dispose();
    super.dispose();
  }

  void save() {
    try {
      for (final condition in [requiredWhen, visibleWhen]) {
        if (condition == null) continue;
        for (final t in condition.atoms) {
          if (!sources
              .any((r) => r.name == t.field && r.options.contains(t.equals))) {
            throw const FormatException('راجع الحقول المحفزة وقيمها.');
          }
        }
      }
      final rule = TemplateFieldRule.parse({
        'name': widget.name,
        'kind': kind,
        'required': requiredField,
        'options': kind == 'choice'
            ? options.text
                .split('\n')
                .map((v) => v.trim())
                .where((v) => v.isNotEmpty)
                .toList()
            : <String>[],
        if (requiredWhen != null) 'requiredWhen': requiredWhen!.toJson(),
        if (visibleWhen != null) 'visibleWhen': visibleWhen!.toJson()
      });
      // Reject breaking other definitions before closing this dialog.
      final all = [
        ...widget.otherRules.where((r) => r.name != widget.name),
        rule
      ];
      TemplateFieldRules.read(TemplateFieldRules.encode(all),
          all.map((r) => '{{${r.name}}}').join(' '));
      Navigator.pop(context, rule);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: Text('تعريف حقل: ${widget.name}'),
          content: SizedBox(
              width: 620,
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    AcademyDropdownFormField<String>(
                        isExpanded: true,
                        initialValue: kind,
                        decoration:
                            const InputDecoration(labelText: 'نوع الحقل'),
                        items: [
                          for (final e in TemplateFieldRule.kinds.entries)
                            DropdownMenuItem(value: e.key, child: Text(e.value))
                        ],
                        onChanged: (v) {
                          if (v != null) setState(() => kind = v);
                        }),
                    SwitchListTile(
                        value: requiredField,
                        onChanged: (v) => setState(() {
                              requiredField = v;
                              if (v) requiredWhen = null;
                            }),
                        title: const Text('إلزامي عند ظهوره')),
                    if (kind == 'choice')
                      TextField(
                          controller: options,
                          maxLines: 6,
                          minLines: 3,
                          maxLength: 1220,
                          decoration: const InputDecoration(
                              labelText:
                                  'خيار واحد في كل سطر (حتى 20 خيارًا)')),
                    if (kind == 'date')
                      const Text('يختار من يعبّئ القالب التاريخ من التقويم.'),
                    if (kind == 'integer')
                      const Text('عدد صحيح حتى 15 رقمًا دون أرقام عشرية.'),
                    const Divider(),
                    TemplateConditionEditor(
                        label: 'الإظهار المشروط',
                        value: visibleWhen,
                        sources: sources,
                        onChanged: (v) => setState(() => visibleWhen = v)),
                    const Text(
                        'عند إخفاء الحقل لن تؤثر قيمته في الشروط اللاحقة ولن تدرج في المستند. يسمح بالتبعيات المتسلسلة دون دورات.'),
                    if (!requiredField) ...[
                      const Divider(),
                      TemplateConditionEditor(
                          label: 'الإلزامية المشروطة',
                          value: requiredWhen,
                          sources: sources,
                          onChanged: (v) => setState(() => requiredWhen = v))
                    ],
                    if (error != null)
                      Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(onPressed: save, child: const Text('اعتماد التعريف'))
          ]);
}
