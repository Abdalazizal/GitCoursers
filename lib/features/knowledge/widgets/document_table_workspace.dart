import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/academy_dropdown.dart';
import 'document_table_analysis_dialog.dart';
import 'package:flutter/services.dart';
import 'document_table_batch_dialog.dart';
import '../../../core/knowledge/editor/document_table_transfer.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_table.dart';
import '../../../core/knowledge/editor/document_table_history.dart';
import 'knowledge_editor_design.dart';
import 'document_preview_panel.dart';
import 'knowledge_account_fence.dart';

/// Editing a single table only; no write is made until the outer document tool
/// returns and the caller rechecks the document and session.
class DocumentTableWorkspace extends StatefulWidget {
  const DocumentTableWorkspace(
      {super.key, required this.initial, required this.account});
  final DocumentTable initial;
  final String? account;
  @override
  State<DocumentTableWorkspace> createState() => _TableState();
}

class _TableState extends State<DocumentTableWorkspace> {
  late final history = DocumentTableHistory(widget.initial);
  int page = 0, column = 0;
  String? error;
  DocumentTable get table => history.current;
  void update(DocumentTable Function() action) {
    try {
      final next = action();
      setState(() {
        history.apply(next);
        error = null;
        column = column.clamp(0, next.columns - 1).toInt();
      });
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  Future<bool> confirm(String label) async =>
      (await showDialog<bool>(
          context: context,
          builder: (ctx) => KnowledgeAccountFence(
              account: widget.account,
              child: AlertDialog(
                  title: const Text('تأكيد التعديل'),
                  content: Text(label),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('تأكيد'))
                  ])))) ==
      true;
  Future<void> edit(int row, int col) async {
    String value = table.rows[row][col];
    final base = table;
    final result = await showDialog<String>(
        context: context,
        builder: (ctx) => KnowledgeAccountFence(
            account: widget.account,
            child: AlertDialog(
                title: Text(row == 0
                    ? 'عنوان العمود ${col + 1}'
                    : 'الصف $row • العمود ${col + 1}'),
                content: TextFormField(
                    initialValue: value,
                    maxLength: DocumentTable.maxCellLength,
                    maxLines: 3,
                    onChanged: (v) => value = v),
                actions: [
                  TextButton(
                      onPressed: () => Navigator.pop(ctx),
                      child: const Text('إلغاء')),
                  FilledButton(
                      onPressed: () => Navigator.pop(ctx, value),
                      child: const Text('تطبيق'))
                ])));
    if (mounted && result != null && identical(table, base)) {
      update(() => table.cell(row, col, result));
    }
  }

  Future<void> removeRow(int row) async {
    final base = table;
    if (await confirm('حذف الصف $row وقيمه من المسودة؟') &&
        mounted &&
        identical(table, base)) {
      update(() => table.removeRow(row));
    }
  }

  Future<void> removeColumn() async {
    final base = table, c = column;
    if (await confirm('حذف العمود ${c + 1} وجميع قيمه من المسودة؟') &&
        mounted &&
        identical(table, base)) {
      update(() => table.removeColumn(c));
    }
  }

  Future<void> batch() async {
    final base = table;
    final next = await showDialog<DocumentTable>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: widget.account,
            child: DocumentTableBatchDialog(
                table: base, account: widget.account, column: column)));
    if (mounted && next != null && identical(base, table)) update(() => next);
  }

  Future<void> analyzeTable() async {
    final base = table;
    final next = await showDialog<DocumentTable>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: widget.account,
            child: DocumentTableAnalysisDialog(table: base, column: column)));
    if (mounted && next != null && identical(base, table)) update(() => next);
  }

  Future<void> importTable() async {
    final base = table;
    final next = await showDialog<DocumentTable>(
        context: context,
        builder: (_) => DocumentTableTransferDialog(account: widget.account));
    if (mounted && next != null && identical(base, table)) update(() => next);
  }

  Future<void> exportTable() async {
    try {
      final base = table, text = DocumentTableTransfer.spreadsheetText(base);
      if (!await confirm(
              'نسخ الجدول إلى الحافظة؟ قد تتاح الحافظة لتطبيقات أخرى. تُحمى الخلايا ذات بادئات الصيغ عند لصقها في الجداول الحسابية.') ||
          !mounted ||
          !identical(base, table)) {
        return;
      }
      await Clipboard.setData(ClipboardData(text: text));
      if (mounted) setState(() => error = null);
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = table,
        scheme = Theme.of(context).colorScheme,
        pages = t.bodyRows == 0 ? 1 : (t.bodyRows + 7) ~/ 8,
        current = page.clamp(0, pages - 1).toInt();
    return AlertDialog(
        title: const Text('مصمم الجداول'),
        content: SizedBox(
            width: 720,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Text(
                      '${t.columns} عمود • ${t.bodyRows} صف • تعديل المسودة فقط'),
                  HorizonFlow(spacing: 8, runSpacing: 6, children: [
                    OutlinedButton.icon(
                        onPressed: history.canUndo
                            ? () => setState(() {
                                  history.undo();
                                  column = column
                                      .clamp(0, table.columns - 1)
                                      .toInt();
                                })
                            : null,
                        icon: const Icon(Icons.undo),
                        label: const Text('تراجع')),
                    OutlinedButton.icon(
                        onPressed: history.canRedo
                            ? () => setState(() {
                                  history.redo();
                                  column = column
                                      .clamp(0, table.columns - 1)
                                      .toInt();
                                })
                            : null,
                        icon: const Icon(Icons.redo),
                        label: const Text('إعادة')),
                    OutlinedButton.icon(
                        onPressed: t.columns < DocumentTable.maxColumns
                            ? () => update(t.addColumn)
                            : null,
                        icon: const Icon(Icons.view_column_outlined),
                        label: const Text('إضافة عمود')),
                    OutlinedButton.icon(
                        onPressed: t.bodyRows < DocumentTable.maxBodyRows
                            ? () => update(t.addRow)
                            : null,
                        icon: const Icon(Icons.add),
                        label: const Text('إضافة صف'))
                  ]),
                  HorizonFlow(
                      spacing: KnowledgeEditorDesign.space(context, 8),
                      children: [
                        OutlinedButton.icon(
                            onPressed: batch,
                            icon: const Icon(Icons.checklist),
                            label: const Text('إدارة جماعية')),
                        OutlinedButton.icon(
                            onPressed: analyzeTable,
                            icon: const Icon(Icons.analytics_outlined),
                            label: const Text('تحليل وتنظيف')),
                        OutlinedButton.icon(
                            onPressed: importTable,
                            icon: const Icon(Icons.paste),
                            label: const Text('استيراد TSV')),
                        OutlinedButton.icon(
                            onPressed: exportTable,
                            icon: const Icon(Icons.copy),
                            label: const Text('نسخ TSV آمن'))
                      ]),
                  const Divider(),
                  AcademyDropdownFormField<int>(
                      key: ValueKey('column:${t.columns}:$column'),
                      initialValue: column,
                      isExpanded: true,
                      decoration:
                          const InputDecoration(labelText: 'إدارة العمود'),
                      items: [
                        for (var c = 0; c < t.columns; c++)
                          DropdownMenuItem(
                              value: c,
                              child: Text('${c + 1} — ${t.rows.first[c]}',
                                  overflow: TextOverflow.ellipsis))
                      ],
                      onChanged: (v) {
                        if (v != null) setState(() => column = v);
                      }),
                  AcademyDropdownFormField<String>(
                      isExpanded: true,
                      key: ValueKey('alignment:$column:${t.alignment[column]}'),
                      initialValue: t.alignment[column],
                      decoration:
                          const InputDecoration(labelText: 'محاذاة Markdown'),
                      items: const [
                        DropdownMenuItem(
                            value: 'default', child: Text('افتراضي')),
                        DropdownMenuItem(value: 'left', child: Text('يسار')),
                        DropdownMenuItem(value: 'center', child: Text('وسط')),
                        DropdownMenuItem(value: 'right', child: Text('يمين'))
                      ],
                      onChanged: (v) {
                        if (v != null) update(() => table.align(column, v));
                      }),
                  HorizonFlow(spacing: 8, children: [
                    OutlinedButton(
                        onPressed: column == 0
                            ? null
                            : () => update(
                                () => table.moveColumn(column, column - 1)),
                        child: const Text('نقل العمود للخلف')),
                    OutlinedButton(
                        onPressed: column + 1 >= t.columns
                            ? null
                            : () => update(
                                () => table.moveColumn(column, column + 1)),
                        child: const Text('نقل العمود للأمام')),
                    TextButton(
                        onPressed: t.columns <= 1 ? null : removeColumn,
                        child: const Text('حذف العمود'))
                  ]),
                  const Text('اضغط خلية لتحريرها؛ اسحب أفقيًا لرؤية الأعمدة.'),
                  SingleChildScrollView(
                      scrollDirection: Axis.horizontal,
                      child: DataTable(
                          headingRowColor:
                              WidgetStatePropertyAll(scheme.primaryContainer),
                          columns: [
                            const DataColumn(label: Text('الصف')),
                            for (var c = 0; c < t.columns; c++)
                              DataColumn(
                                  label: InkWell(
                                      onTap: () => edit(0, c),
                                      child: SizedBox(
                                          width: 110,
                                          child: Text(
                                              t.rows.first[c].isEmpty
                                                  ? 'عنوان ${c + 1}'
                                                  : t.rows.first[c],
                                              overflow:
                                                  TextOverflow.ellipsis)))),
                            const DataColumn(label: Text('التحكم'))
                          ],
                          rows: [
                            for (var r = current * 8 + 1;
                                r < t.rows.length && r < current * 8 + 9;
                                r++)
                              DataRow(cells: [
                                DataCell(Text('$r')),
                                for (var c = 0; c < t.columns; c++)
                                  DataCell(
                                      SizedBox(
                                          width: 110,
                                          child: Text(
                                              t.rows[r][c].isEmpty
                                                  ? '—'
                                                  : t.rows[r][c],
                                              overflow: TextOverflow.ellipsis)),
                                      onTap: () => edit(r, c)),
                                DataCell(Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      IconButton(
                                          tooltip: 'نقل الصف لأعلى',
                                          onPressed: r == 1
                                              ? null
                                              : () => update(() =>
                                                  table.moveRow(r, r - 1)),
                                          icon: const Icon(Icons.arrow_upward)),
                                      IconButton(
                                          tooltip: 'نقل الصف لأسفل',
                                          onPressed: r == t.bodyRows
                                              ? null
                                              : () => update(() =>
                                                  table.moveRow(r, r + 1)),
                                          icon:
                                              const Icon(Icons.arrow_downward)),
                                      IconButton(
                                          tooltip: 'حذف الصف',
                                          onPressed: () => removeRow(r),
                                          icon:
                                              const Icon(Icons.delete_outline))
                                    ]))
                              ])
                          ])),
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
                  if (error != null)
                    Text(error!, style: TextStyle(color: scheme.error)),
                  OutlinedButton.icon(
                      onPressed: () => showDialog<void>(
                          context: context,
                          builder: (ctx) => KnowledgeAccountFence(
                              account: widget.account,
                              child: AlertDialog(
                                  title: const Text('معاينة الجدول'),
                                  content: SizedBox(
                                      width: 620,
                                      child: SingleChildScrollView(
                                          child: Padding(
                                              padding:
                                                  KnowledgeEditorDesign.padding(
                                                      context, 8),
                                              child: DocumentPreviewPanel(
                                                  source: t.markdown())))),
                                  actions: [
                                    TextButton(
                                        onPressed: () => Navigator.pop(ctx),
                                        child: const Text('رجوع'))
                                  ]))),
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('معاينة')),
                  const Text(
                      'يدعم الجداول النصية البسيطة. الرمز | أو الشرطة المائلة العكسية أو علامة الكود أو الأسطر الجديدة داخل الخلايا غير مدعومة. قد يُوحّد تنسيق المسافات داخل الجدول المعدل.'),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: () => Navigator.pop(context, t),
              child: const Text('تطبيق على المسودة'))
        ]);
  }
}
