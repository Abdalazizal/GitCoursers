import '../../../app/widgets/horizon_flow.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'knowledge_editor_design.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/portable_templates/template_pack.dart';
import '../../../core/knowledge/portable_templates/template_import_plan.dart';
import '../../../core/catalog/section_records.dart';
import '../../../core/knowledge/editor/template_field_rules.dart';
import 'document_preview_panel.dart';

class TemplatePackImportDialog extends StatefulWidget {
  const TemplatePackImportDialog(
      {super.key, required this.pack, required this.local});
  final TemplatePack pack;
  final List<Map<String, dynamic>> local;
  @override
  State<TemplatePackImportDialog> createState() => _ImportState();
}

class _ImportState extends State<TemplatePackImportDialog> {
  late final Set<int> selected = {
    for (var i = 0; i < widget.pack.entries.length; i++) i
  };
  final now = DateTime.now();
  String query = '';
  int shown = 30;
  static const labels = {
    'add': 'إضافة',
    'rename': 'إضافة باسم مختلف',
    'same': 'مطابق موجود',
    'previous': 'استورد سابقًا؛ محفوظ دون استبدال',
    'capacity': 'تجاوز سعة المكتبة',
    'excluded': 'غير محدد'
  };
  @override
  Widget build(BuildContext context) {
    final plan = TemplateImportPlan.build(
        pack: widget.pack, local: widget.local, selected: selected, now: now);
    final q = SectionRecords.normalized(query),
        rows = plan.items
            .where((r) => SectionRecords.normalized(
                    '${r.entry.title} ${r.entry.description} ${r.title}')
                .contains(q))
            .toList();
    return AlertDialog(
        title: const Text('معاينة استيراد القوالب'),
        content: SizedBox(
            width: 620,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const Text(
                      'الحزمة غير موقعة؛ راجع محتواها قبل الاستيراد. لا تستبدل القوالب أو سجل مراجعاتها. تُنشأ القوالب الجديدة محليًا فقط.'),
                  Text(
                      '${plan.added} قالبًا سيضاف • ${plan.next.length} من 300 بعد الاعتماد'),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration:
                          const InputDecoration(labelText: 'بحث في القوالب'),
                      onChanged: (v) => setState(() {
                            query = v;
                            shown = 30;
                          })),
                  HorizonFlow(spacing: 8, children: [
                    TextButton(
                        onPressed: () => setState(
                            () => selected.addAll(rows.map((r) => r.index))),
                        child: const Text('تحديد نتائج البحث')),
                    TextButton(
                        onPressed: () => setState(
                            () => selected.removeAll(rows.map((r) => r.index))),
                        child: const Text('إلغاء تحديد النتائج'))
                  ]),
                  for (final r in rows.take(shown))
                    Card(
                        child: Column(children: [
                      CheckboxListTile(
                          value: selected.contains(r.index),
                          onChanged: (v) => setState(() {
                                if (v == true) {
                                  selected.add(r.index);
                                } else {
                                  selected.remove(r.index);
                                }
                              }),
                          title: Text(r.title),
                          subtitle: Text(
                              '${labels[r.status]}\n${r.entry.description}')),
                      ExpansionTile(
                          title: const Text('معاينة المحتوى'),
                          children: [
                            Padding(
                                padding:
                                    KnowledgeEditorDesign.padding(context, 12),
                                child: DocumentPreviewPanel(
                                    source: r.entry.markdown))
                          ]),
                      if (r.entry.fieldRules.isNotEmpty)
                        ExpansionTile(
                            title: Text(
                                'تعريفات الحقول (${r.entry.fieldRules.length})'),
                            children: [
                              for (final rule in r.entry.fieldRules)
                                ListTile(
                                    title: Text(rule.name),
                                    subtitle: Text(
                                        '${TemplateFieldRule.kinds[rule.kind]} • ${rule.isRequired ? 'إلزامي' : rule.requiredWhen != null ? 'إلزامي مشروط' : 'اختياري'}${rule.visibleWhen != null ? ' • إظهار مشروط' : ''}${rule.options.isEmpty ? '' : ' • ${rule.options.join('، ')}'}'))
                            ])
                    ])),
                  if (rows.length > shown)
                    TextButton(
                        onPressed: () => setState(() => shown += 30),
                        child: Text('عرض المزيد (${rows.length - shown})')),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed:
                  plan.added == 0 ? null : () => Navigator.pop(context, plan),
              child: Text('إضافة ${plan.added} دون استبدال'))
        ]);
  }
}
