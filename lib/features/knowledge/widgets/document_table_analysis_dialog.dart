import '../../../app/widgets/horizon_info_chip.dart';
import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_dropdown.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_table.dart';
import '../../../core/knowledge/editor/document_table_analysis.dart';
import 'document_preview_panel.dart';
import 'knowledge_editor_design.dart';

class DocumentTableAnalysisDialog extends StatefulWidget {
  const DocumentTableAnalysisDialog(
      {super.key, required this.table, required this.column});
  final DocumentTable table;
  final int column;
  @override
  State<DocumentTableAnalysisDialog> createState() => _AnalysisState();
}

class _AnalysisState extends State<DocumentTableAnalysisDialog> {
  late int column = widget.column;
  final columns = <int>{};
  DocumentTable? plan;
  String? error;
  bool approved = false;
  void invalidate() {
    plan = null;
    error = null;
    approved = false;
  }

  void preview(bool transpose) {
    try {
      final t = transpose
          ? DocumentColumnAnalysis.transpose(widget.table)
          : DocumentColumnAnalysis.deduplicate(widget.table, columns);
      setState(() {
        plan = t;
        approved = false;
        error = null;
      });
    } on FormatException catch (e) {
      setState(() {
        invalidate();
        error = e.message;
      });
    }
  }

  String number(double? value) =>
      value == null ? '—' : value.toStringAsPrecision(8);
  @override
  Widget build(BuildContext context) {
    final t = widget.table, a = DocumentColumnAnalysis.inspect(t, column);
    return AlertDialog(
        title: const Text('تحليل الجدول وتنظيفه'),
        content: SizedBox(
            width: 680,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  AcademyDropdownFormField<int>(
                      isExpanded: true,
                      initialValue: column,
                      decoration:
                          const InputDecoration(labelText: 'عمود التحليل'),
                      items: [
                        for (var c = 0; c < t.columns; c++)
                          DropdownMenuItem(
                              value: c,
                              child: Text('${c + 1} — ${t.rows.first[c]}'))
                      ],
                      onChanged: (v) => setState(() => column = v ?? 0)),
                  HorizonFlow(
                      spacing: KnowledgeEditorDesign.space(context, 8),
                      runSpacing: 6,
                      children: [
                        for (final item in [
                          ('القيم', '${a.count}'),
                          ('فارغة', '${a.blank}'),
                          ('رقمية', '${a.numeric}'),
                          ('غير رقمية', '${a.invalid}'),
                          ('مختلفة', '${a.distinct}'),
                          ('المجموع الرقمي', number(a.sum)),
                          ('المتوسط الرقمي', number(a.average)),
                          ('الأدنى', number(a.min)),
                          ('الأعلى', number(a.max))
                        ])
                          HorizonInfoChip(label: Text('${item.$1}: ${item.$2}'))
                      ]),
                  const Text(
                      'المؤشرات على القيم الرقمية الصالحة فقط؛ لا تُفسر الصيغ.'),
                  const Divider(),
                  const Text(
                      'إزالة الصفوف المتكررة بحسب الأعمدة المختارة (تطابق حرفي):'),
                  Wrap(spacing: 8, children: [
                    for (var c = 0; c < t.columns; c++)
                      FilterChip(
                          label: Text('${c + 1} — ${t.rows.first[c]}'),
                          selected: columns.contains(c),
                          onSelected: (v) => setState(() {
                                if (v) {
                                  columns.add(c);
                                } else {
                                  columns.remove(c);
                                }
                                invalidate();
                              }))
                  ]),
                  OutlinedButton.icon(
                      onPressed: columns.isEmpty ? null : () => preview(false),
                      icon: const Icon(Icons.filter_alt_outlined),
                      label: const Text('معاينة إزالة التكرار')),
                  OutlinedButton.icon(
                      onPressed: () => preview(true),
                      icon: const Icon(Icons.swap_vert),
                      label: const Text('تبديل الصفوف والأعمدة')),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  if (plan != null) ...[
                    Text(
                        'النتيجة: ${plan!.bodyRows} صف • ${plan!.columns} عمود'),
                    DocumentPreviewPanel(
                        key: ValueKey(plan), source: plan!.markdown()),
                    CheckboxListTile(
                        value: approved,
                        onChanged: (v) => setState(() => approved = v == true),
                        title: const Text(
                            'اعتماد النتيجة على المسودة؛ يمكن التراجع'))
                  ]
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: approved && plan != null
                  ? () => Navigator.pop(context, plan)
                  : null,
              child: const Text('تطبيق'))
        ]);
  }
}
