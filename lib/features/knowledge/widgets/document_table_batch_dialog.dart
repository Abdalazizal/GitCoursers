import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_dropdown.dart';
import '../../../app/text_limits.dart';
import '../../../core/knowledge/editor/document_table_analysis.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../../../core/knowledge/editor/document_table.dart';
import '../../../core/knowledge/editor/document_table_batch.dart';
import '../../../core/knowledge/editor/document_table_transfer.dart';
import 'knowledge_account_fence.dart';
import 'knowledge_editor_design.dart';
import 'document_preview_panel.dart';

/// Select, inspect and apply one atomic batch to the parent table draft.
class DocumentTableBatchDialog extends StatefulWidget {
  const DocumentTableBatchDialog(
      {super.key,
      required this.table,
      required this.account,
      required this.column});
  final DocumentTable table;
  final String? account;
  final int column;
  @override
  State<DocumentTableBatchDialog> createState() => _State();
}

class _State extends State<DocumentTableBatchDialog> {
  final selected = <int>{};
  String query = '', value = '', replaceQuery = '', action = 'fill';
  bool onlyColumn = false,
      numeric = false,
      descending = false,
      confirmed = false;
  int page = 0;
  DocumentTable? plan;
  String? error;
  late int column = widget.column;
  void invalidate() {
    plan = null;
    confirmed = false;
    error = null;
  }

  void calculate() {
    try {
      final t = widget.table,
          result = switch (action) {
            'fill' => DocumentTableBatch.fill(t, column, selected, value),
            'remove' => DocumentTableBatch.remove(t, selected),
            'duplicate' => DocumentTableBatch.duplicate(t, selected),
            'replace' => DocumentColumnAnalysis.replace(
                t, column, selected, replaceQuery, value),
            _ => DocumentTableBatch.sort(t, column,
                numeric: numeric, descending: descending)
          };
      setState(() {
        plan = result;
        confirmed = false;
        error = null;
      });
    } on FormatException catch (e) {
      setState(() {
        plan = null;
        error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.table,
        hits = DocumentTableBatch.matching(t, query,
                column: onlyColumn ? column : null)
            .toList(),
        pages = hits.isEmpty ? 1 : (hits.length + 9) ~/ 10,
        current = page.clamp(0, pages - 1).toInt();
    return AlertDialog(
        title: const Text('إدارة الجدول جماعيًا'),
        content: SizedBox(
            width: 640,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Text(
                      'الصفوف المحددة ${selected.length} من ${t.bodyRows} • لا يتغير رأس الجدول'),
                  AcademyDropdownFormField<int>(
                      isExpanded: true,
                      initialValue: column,
                      decoration: const InputDecoration(labelText: 'العمود'),
                      items: [
                        for (var c = 0; c < t.columns; c++)
                          DropdownMenuItem(
                              value: c,
                              child: Text('${c + 1}: ${t.rows.first[c]}',
                                  overflow: TextOverflow.ellipsis))
                      ],
                      onChanged: (v) => setState(() {
                            column = v ?? 0;
                            page = 0;
                            invalidate();
                          })),
                  AcademyDropdownFormField<String>(
                      isExpanded: true,
                      initialValue: action,
                      decoration:
                          const InputDecoration(labelText: 'العملية الجماعية'),
                      items: const [
                        DropdownMenuItem(
                            value: 'fill',
                            child: Text('تعبئة العمود في الصفوف المحددة')),
                        DropdownMenuItem(
                            value: 'replace',
                            child: Text('استبدال حرفي في الخلايا المحددة')),
                        DropdownMenuItem(
                            value: 'duplicate',
                            child: Text('تكرار الصفوف المحددة')),
                        DropdownMenuItem(
                            value: 'remove', child: Text('حذف الصفوف المحددة')),
                        DropdownMenuItem(
                            value: 'sort', child: Text('ترتيب جميع الصفوف'))
                      ],
                      onChanged: (v) => setState(() {
                            action = v ?? 'fill';
                            invalidate();
                          })),
                  if (action == 'sort') ...[
                    SwitchListTile(
                        value: numeric,
                        onChanged: (v) => setState(() {
                              numeric = v;
                              invalidate();
                            }),
                        title:
                            const Text('ترتيب رقمي (يرفض القيم غير الرقمية)')),
                    SwitchListTile(
                        value: descending,
                        onChanged: (v) => setState(() {
                              descending = v;
                              invalidate();
                            }),
                        title: const Text('تنازلي'))
                  ] else ...[
                    TextField(
                        maxLength: 300,
                        decoration: const InputDecoration(
                            labelText: 'بحث في الصفوف',
                            prefixIcon: Icon(Icons.search)),
                        onChanged: (v) => setState(() {
                              query = v;
                              page = 0;
                            })),
                    CheckboxListTile(
                        value: onlyColumn,
                        onChanged: (v) => setState(() {
                              onlyColumn = v == true;
                              page = 0;
                            }),
                        title: const Text('البحث في العمود المحدد فقط')),
                    HorizonFlow(spacing: 8, children: [
                      OutlinedButton(
                          onPressed: hits.isEmpty
                              ? null
                              : () => setState(() {
                                    selected.addAll(hits);
                                    invalidate();
                                  }),
                          child: Text('تحديد نتائج البحث (${hits.length})')),
                      TextButton(
                          onPressed: selected.isEmpty
                              ? null
                              : () => setState(() {
                                    selected.clear();
                                    invalidate();
                                  }),
                          child: const Text('إلغاء التحديد'))
                    ]),
                    for (final r in hits.skip(current * 10).take(10))
                      CheckboxListTile(
                          dense: true,
                          value: selected.contains(r),
                          title: Text('الصف $r'),
                          subtitle: Text(t.rows[r].join(' • '),
                              maxLines: 2, overflow: TextOverflow.ellipsis),
                          onChanged: (v) => setState(() {
                                if (v == true) {
                                  selected.add(r);
                                } else {
                                  selected.remove(r);
                                }
                                invalidate();
                              })),
                    Row(children: [
                      IconButton(
                          tooltip: 'الصفحة السابقة',
                          onPressed: current == 0
                              ? null
                              : () => setState(() => page = current - 1),
                          icon: const Icon(Icons.chevron_right)),
                      Expanded(
                          child: Text('${current + 1} / $pages',
                              textAlign: TextAlign.center)),
                      IconButton(
                          tooltip: 'الصفحة التالية',
                          onPressed: current + 1 >= pages
                              ? null
                              : () => setState(() => page = current + 1),
                          icon: const Icon(Icons.chevron_left))
                    ]),
                    if (action == 'replace')
                      TextField(
                          maxLength: DocumentTable.maxCellLength,
                          decoration: const InputDecoration(
                              labelText: 'النص المطلوب استبداله'),
                          onChanged: (v) => setState(() {
                                replaceQuery = v;
                                invalidate();
                              })),
                    if (action == 'fill' || action == 'replace')
                      TextField(
                          maxLength: DocumentTable.maxCellLength,
                          decoration: const InputDecoration(
                              labelText: 'القيمة الجديدة (فارغة للمسح)'),
                          onChanged: (v) => setState(() {
                                value = v;
                                invalidate();
                              })),
                  ],
                  OutlinedButton.icon(
                      onPressed: action != 'sort' && selected.isEmpty
                          ? null
                          : calculate,
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('معاينة العملية')),
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  if (plan != null) ...[
                    Text(
                        'النتيجة: ${plan!.bodyRows} صفًا • ${plan!.columns} عمودًا'),
                    DocumentPreviewPanel(
                        key: ValueKey(plan!.markdown()),
                        source: plan!.markdown()),
                    CheckboxListTile(
                        value: confirmed,
                        onChanged: (v) => setState(() => confirmed = v == true),
                        title:
                            const Text('أوافق على تطبيق النتيجة على المسودة.'))
                  ],
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: plan == null || !confirmed
                  ? null
                  : () => Navigator.pop(context, plan),
              child: const Text('تطبيق'))
        ]);
  }
}

class DocumentTableTransferDialog extends StatefulWidget {
  const DocumentTableTransferDialog({super.key, required this.account});
  final String? account;
  @override
  State<DocumentTableTransferDialog> createState() => _TransferState();
}

class _TransferState extends State<DocumentTableTransferDialog> {
  final input = TextEditingController();
  DocumentTable? parsed;
  String? error;
  bool confirmed = false;
  @override
  void dispose() {
    input.dispose();
    super.dispose();
  }

  Future<void> paste() async {
    try {
      final raw = await Clipboard.getData(Clipboard.kTextPlain);
      if (!mounted || raw?.text == null) return;
      final text = raw!.text!;
      if (text.length > DocumentTableTransfer.maxChars) {
        throw const FormatException('بيانات الحافظة كبيرة جدًا.');
      }
      setState(() {
        input.text = text;
        parsed = null;
        confirmed = false;
        error = null;
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  void parse() {
    try {
      final t = DocumentTableTransfer.parse(input.text);
      setState(() {
        parsed = t;
        confirmed = false;
        error = null;
      });
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => KnowledgeAccountFence(
      account: widget.account,
      child: AlertDialog(
          title: const Text('استيراد جدول نصي TSV'),
          content: SizedBox(
              width: 640,
              child: SingleChildScrollView(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: [
                    const Text(
                        'الصق خلايا مفصولة بعلامة تبويب. الصف الأول هو الرأس. سيتم استبدال الجدول الحالي عند التطبيق؛ لا تُفسّر الصيغ.'),
                    OutlinedButton.icon(
                        onPressed: paste,
                        icon: const Icon(Icons.paste),
                        label: const Text('لصق من الحافظة')),
                    TextField(
                        inputFormatters: [
                          LengthLimitingTextInputFormatter(TextLimits.long)
                        ],
                        controller: input,
                        maxLines: 5,
                        onChanged: (_) => setState(() {
                              parsed = null;
                              confirmed = false;
                              error = null;
                            })),
                    OutlinedButton(
                        onPressed: parse, child: const Text('فحص ومعاينة')),
                    if (error != null)
                      Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error)),
                    if (parsed != null) ...[
                      Text(
                          '${parsed!.columns} عمودًا • ${parsed!.bodyRows} صفًا'),
                      Padding(
                          padding: KnowledgeEditorDesign.padding(context, 8),
                          child: DocumentPreviewPanel(
                              key: ValueKey(parsed!.markdown()),
                              source: parsed!.markdown())),
                      CheckboxListTile(
                          value: confirmed,
                          onChanged: (v) =>
                              setState(() => confirmed = v == true),
                          title: const Text(
                              'استبدال الجدول الحالي بالجدول المعاين'))
                    ]
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إلغاء')),
            FilledButton(
                onPressed: parsed != null && confirmed
                    ? () => Navigator.pop(context, parsed)
                    : null,
                child: const Text('تطبيق'))
          ]));
}
