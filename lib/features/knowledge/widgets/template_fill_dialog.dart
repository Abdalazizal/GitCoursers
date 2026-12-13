import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'knowledge_editor_design.dart';
import 'package:flutter/material.dart';
import '../../../app/widgets/academy_date_field.dart';
import '../../../core/knowledge/knowledge_templates.dart';
import '../../../core/catalog/section_records.dart';
import 'knowledge_account_fence.dart';
import '../../../core/knowledge/editor/template_field_rules.dart';
import 'document_preview_panel.dart';

/// Bounded field editor for large templates, with explicit missing-field review.
class TemplateFillDialog extends StatefulWidget {
  const TemplateFillDialog(
      {super.key,
      required this.source,
      required this.account,
      required this.limit,
      this.rules = const [],
      this.simulation = false});
  final String source;
  final String? account;
  final int limit;
  final List<TemplateFieldRule> rules;
  final bool simulation;
  @override
  State<TemplateFillDialog> createState() => _FillState();
}

class _FillState extends State<TemplateFillDialog> {
  late final names = KnowledgeTemplates.placeholders(widget.source);
  final values = <String, String>{};
  String query = '';
  int page = 0;
  bool missingOnly = false, errorsOnly = false;
  Set<String> missingAtFilter = {};
  late final ruleMap = {for (final r in widget.rules) r.name: r};
  final _dates = <String, TextEditingController>{};

  @override
  void dispose() {
    for (final c in _dates.values) {
      c.dispose();
    }
    super.dispose();
  }

  Widget field(String name, Map<String, String> errors, Set<String> required) {
    final rule = ruleMap[name],
        label = required.contains(name) ? '$name *' : name;
    if (rule?.kind == 'date') {
      return AcademyDateField(
          key: ValueKey(name),
          controller: _dates.putIfAbsent(
              name, () => TextEditingController(text: values[name] ?? '')),
          label: label,
          decoration: InputDecoration(errorText: errors[name]),
          onChanged: (v) => setState(() => values[name] = v));
    }
    if (rule?.kind == 'choice') {
      return AcademyDropdownFormField<String>(
          key: ValueKey(name),
          initialValue: values[name]?.isEmpty == false ? values[name] : null,
          decoration:
              InputDecoration(labelText: label, errorText: errors[name]),
          isExpanded: true,
          items: [
            const DropdownMenuItem(value: '', child: Text('بدون قيمة')),
            for (final option in rule!.options)
              DropdownMenuItem(
                  value: option,
                  child: Text(option, overflow: TextOverflow.ellipsis))
          ],
          onChanged: (v) => setState(() => values[name] = v ?? ''));
    }
    return TextFormField(
        key: ValueKey(name),
        initialValue: values[name] ?? '',
        maxLength: KnowledgeTemplates.maxPlaceholderValue,
        keyboardType: rule?.kind == 'integer'
            ? const TextInputType.numberWithOptions(signed: true)
            : TextInputType.text,
        decoration: InputDecoration(labelText: label, errorText: errors[name]),
        onChanged: (v) => setState(() => values[name] = v));
  }

  bool complete(String name) =>
      KnowledgeTemplates.fill('{{$name}}', values).missing.isEmpty;
  @override
  Widget build(BuildContext context) {
    final evaluation = TemplateFieldRules.evaluate(widget.rules, values),
        hidden = evaluation.hidden,
        active = names.where((n) => !hidden.contains(n)).toList();
    final q = SectionRecords.normalized(query),
        errors = evaluation.errors,
        filtered = active
            .where((n) =>
                (!missingOnly || missingAtFilter.contains(n)) &&
                (!errorsOnly || errors.containsKey(n)) &&
                SectionRecords.normalized(n).contains(q))
            .toList();
    final pages = filtered.isEmpty ? 1 : (filtered.length + 24) ~/ 25,
        visiblePage = page.clamp(0, pages - 1).toInt();
    final result =
            KnowledgeTemplates.fillForm(widget.source, values, widget.rules),
        tooLong = result.text.length > widget.limit;
    return AlertDialog(
        title: Text(widget.simulation ? 'محاكاة النموذج' : 'تعبئة حقول القالب'),
        content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  if (widget.simulation)
                    const Text(
                        'بيانات تجريبية مؤقتة؛ لن يُنشأ مستند أو تحفظ هذه القيم.'),
                  Text(
                      'تمت تعبئة ${active.length - result.missing.length} من ${active.length} • ${result.text.length} حرفًا'),
                  LinearProgressIndicator(
                      value: active.isEmpty
                          ? 1
                          : (active.length - result.missing.length) /
                              active.length),
                  if (hidden.isNotEmpty) ...[
                    Text(
                        'حقول مخفية وفق الشروط: ${hidden.length}؛ لا تؤثر قيمها في الشروط اللاحقة أو المستند.'),
                    TextButton.icon(
                        onPressed: hidden.any(values.containsKey)
                            ? () => setState(() {
                                  for (final name in hidden) {
                                    values.remove(name);
                                  }
                                })
                            : null,
                        icon: const Icon(Icons.cleaning_services_outlined),
                        label: const Text('مسح القيم المخفية من هذه الجلسة'))
                  ],
                  Text(
                      'الحقول الإلزامية النشطة: ${evaluation.required.length}'),
                  SwitchListTile(
                      title: const Text('عرض الأخطاء الحالية فقط'),
                      value: errorsOnly,
                      onChanged: (v) => setState(() {
                            errorsOnly = v;
                            page = 0;
                          })),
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
                  SwitchListTile(
                      title: const Text('عرض الحقول غير المعبأة فقط'),
                      value: missingOnly,
                      onChanged: (v) => setState(() {
                            missingOnly = v;
                            page = 0;
                            missingAtFilter =
                                names.where((n) => !complete(n)).toSet();
                          })),
                  if (missingOnly)
                    const Text(
                        'تُحفظ قائمة الحقول الناقصة وقت تفعيل التصفية حتى تتمكن من تحريرها؛ أعد تفعيلها للتحديث.'),
                  for (final name in filtered.skip(visiblePage * 25).take(25))
                    Padding(
                        key: ValueKey(name),
                        padding: EdgeInsets.only(
                            bottom: KnowledgeEditorDesign.space(context, 6)),
                        child: field(name, errors, evaluation.required)),
                  Row(children: [
                    IconButton(
                        tooltip: 'السابق',
                        onPressed: visiblePage == 0
                            ? null
                            : () => setState(() => page = visiblePage - 1),
                        icon: const Icon(Icons.chevron_right)),
                    Expanded(
                        child: Text('${visiblePage + 1} / $pages',
                            textAlign: TextAlign.center)),
                    IconButton(
                        tooltip: 'التالي',
                        onPressed: visiblePage + 1 >= pages
                            ? null
                            : () => setState(() => page = visiblePage + 1),
                        icon: const Icon(Icons.chevron_left))
                  ]),
                  if (errors.isNotEmpty)
                    Text(
                        '${errors.length} حقلًا يحتاج إلى تصحيح أو تعبئة قبل المتابعة.',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  if (tooLong)
                    Text('المحتوى يتجاوز الحد (${widget.limit})',
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  OutlinedButton.icon(
                      onPressed: tooLong || errors.isNotEmpty
                          ? null
                          : () async {
                              await showDialog<void>(
                                  context: context,
                                  builder: (ctx) => KnowledgeAccountFence(
                                      account: widget.account,
                                      child: AlertDialog(
                                          title: const Text('معاينة المحتوى'),
                                          content: SizedBox(
                                              width: 600,
                                              child: SingleChildScrollView(
                                                  child: DocumentPreviewPanel(
                                                      source: result.text))),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx),
                                                child: const Text('رجوع'))
                                          ])));
                            },
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('معاينة قبل المتابعة')),
                  if (result.missing.isNotEmpty)
                    Text(
                        'تبقى ${result.missing.length} خانة باسم الحقل الأصلي إذا تابعت.'),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          if (!widget.simulation)
            FilledButton(
                onPressed: tooLong || errors.isNotEmpty
                    ? null
                    : () => Navigator.pop(
                        context, Map<String, String>.of(evaluation.values)),
                child: Text(result.missing.isEmpty
                    ? 'متابعة'
                    : 'متابعة مع الحقول الناقصة'))
        ]);
  }
}
