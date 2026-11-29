import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/template_field_rules.dart';
import 'template_field_rule_dialog.dart';
import 'knowledge_account_fence.dart';
import 'template_dependency_dialog.dart';

class TemplateFieldRulesDialog extends StatefulWidget {
  const TemplateFieldRulesDialog(
      {super.key,
      required this.source,
      required this.initial,
      required this.account});
  final String source;
  final List<TemplateFieldRule> initial;
  final String? account;
  @override
  State<TemplateFieldRulesDialog> createState() => _RulesState();
}

class _RulesState extends State<TemplateFieldRulesDialog> {
  late final names = TemplateFieldRules.names(widget.source);
  late final rules = {for (final r in widget.initial) r.name: r};
  String query = '';
  int page = 0;
  String? error;
  Future<void> edit(String name) async {
    final rule = await showDialog<TemplateFieldRule>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: widget.account,
            child: TemplateFieldRuleDialog(
                name: name,
                initial: rules[name],
                otherRules: rules.values.toList())));
    if (mounted && rule != null) setState(() => rules[name] = rule);
  }

  @override
  Widget build(BuildContext context) {
    final visible = names
            .where((n) => n.toLowerCase().contains(query.trim().toLowerCase()))
            .toList(),
        orphan = rules.keys.where((n) => !names.contains(n)).toList();
    final pages = visible.isEmpty ? 1 : (visible.length + 24) ~/ 25;
    final current = page.clamp(0, pages - 1).toInt();
    return AlertDialog(
        title: const Text('تصميم حقول النموذج'),
        content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Text(
                      'تعريفات ${rules.length} / 100 • حقول القالب ${names.length}'),
                  const Text(
                      'الحقل غير المعرّف يبقى نصًا اختياريًا. لا تُخزن القيم المدخلة مع القالب.'),
                  if (orphan.isNotEmpty) ...[
                    const Text(
                        'تعريفات لم تعد موجودة بعد تعديل النص. احذفها صراحة قبل الحفظ.'),
                    for (final n in orphan)
                      ListTile(
                          title: Text(n),
                          trailing: IconButton(
                              tooltip: 'إزالة التعريف اليتيم',
                              onPressed: () => setState(() => rules.remove(n)),
                              icon: const Icon(Icons.delete_outline)))
                  ],
                  OutlinedButton.icon(
                      onPressed: () => showDialog<void>(
                          context: context,
                          builder: (_) => KnowledgeAccountFence(
                              account: widget.account,
                              child: TemplateDependencyDialog(
                                  rules: rules.values.toList()))),
                      icon: const Icon(Icons.account_tree_outlined),
                      label: const Text('خريطة التبعيات وترتيب التنفيذ')),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration:
                          const InputDecoration(labelText: 'بحث في الحقول'),
                      onChanged: (v) => setState(() {
                            query = v;
                            page = 0;
                          })),
                  for (final name in visible.skip(current * 25).take(25))
                    Card(
                        child: ListTile(
                            title: Text(name),
                            subtitle: Text(rules[name] == null
                                ? 'نص اختياري افتراضي'
                                : '${TemplateFieldRule.kinds[rules[name]!.kind]} • ${rules[name]!.isRequired ? 'إلزامي' : rules[name]!.requiredWhen != null ? 'إلزامي مشروط' : 'اختياري'}${rules[name]!.visibleWhen != null ? ' • إظهار مشروط' : ''}'),
                            onTap:
                                rules.length >= 100 && !rules.containsKey(name)
                                    ? null
                                    : () => edit(name),
                            trailing: rules.containsKey(name)
                                ? IconButton(
                                    tooltip: 'إزالة التعريف',
                                    onPressed: () =>
                                        setState(() => rules.remove(name)),
                                    icon: const Icon(Icons.delete_outline))
                                : const Icon(Icons.edit_outlined))),
                  if (pages > 1)
                    Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          TextButton(
                              onPressed: current == 0
                                  ? null
                                  : () => setState(() => page = current - 1),
                              child: const Text('السابق')),
                          Text('${current + 1} / $pages'),
                          TextButton(
                              onPressed: current + 1 >= pages
                                  ? null
                                  : () => setState(() => page = current + 1),
                              child: const Text('التالي'))
                        ]),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: orphan.isNotEmpty
                  ? null
                  : () {
                      try {
                        final checked = TemplateFieldRules.read(
                            TemplateFieldRules.encode(rules.values),
                            widget.source);
                        Navigator.pop(context, checked);
                      } on FormatException catch (e) {
                        setState(() => error = e.message);
                      }
                    },
              child: const Text('اعتماد الحقول'))
        ]);
  }
}
