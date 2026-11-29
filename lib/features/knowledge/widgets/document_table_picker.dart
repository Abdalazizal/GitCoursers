import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_table.dart';
import '../../../core/knowledge/editor/document_table_index.dart';
import 'document_table_workspace.dart';
import 'knowledge_account_fence.dart';

class DocumentTablePicker extends StatefulWidget {
  const DocumentTablePicker(
      {super.key,
      required this.source,
      required this.limit,
      required this.account});
  final String source;
  final int limit;
  final String? account;
  @override
  State<DocumentTablePicker> createState() => _PickerState();
}

class _PickerState extends State<DocumentTablePicker> {
  List<DocumentTableSpan> tables = [];
  String? error;
  bool blocked = false;
  @override
  void initState() {
    super.initState();
    try {
      tables = DocumentTableIndex.scan(widget.source);
    } on FormatException catch (e) {
      blocked = true;
      error = e.message;
    }
  }

  Future<void> open(DocumentTableSpan? span) async {
    final next = await showDialog<DocumentTable>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: widget.account,
            child: DocumentTableWorkspace(
                initial: span?.table ?? DocumentTable.blank(3, 2),
                account: widget.account)));
    if (!mounted || next == null) return;
    try {
      final text = span == null
          ? DocumentTableIndex.append(widget.source, next, limit: widget.limit)
          : next.markdown() == span.table.markdown()
              ? widget.source
              : span.replace(widget.source, next, limit: widget.limit);
      Navigator.pop(context, text);
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('إدارة جداول المستند'),
          content: SizedBox(
              width: 560,
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    Text('الجداول البسيطة القابلة للتحرير: ${tables.length}'),
                    const Text(
                        'الجداول غير المدعومة تبقى في النص كما هي. لا يغيّر المصمم بقية المستند.'),
                    if (!blocked)
                      OutlinedButton.icon(
                          onPressed: () => open(null),
                          icon: const Icon(Icons.add),
                          label: const Text('إضافة جدول في نهاية المستند')),
                    for (final span in tables)
                      Card(
                          child: ListTile(
                              title: Text(span.table.rows.first.join(' • '),
                                  maxLines: 2, overflow: TextOverflow.ellipsis),
                              subtitle: Text(
                                  '${span.table.columns} أعمدة • ${span.table.bodyRows} صفوف'),
                              onTap: () => open(span))),
                    if (error != null)
                      Text(error!,
                          style: TextStyle(
                              color: Theme.of(context).colorScheme.error))
                  ]))),
          actions: [
            TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('إغلاق'))
          ]);
}
