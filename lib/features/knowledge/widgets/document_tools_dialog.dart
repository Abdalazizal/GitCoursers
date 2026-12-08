import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import 'document_batch_replace_dialog.dart';
import 'knowledge_editor_design.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_search.dart';
import '../../../core/knowledge/editor/document_outline.dart';
import '../../../core/knowledge/editor/document_health.dart';
import 'document_health_panel.dart';
import 'document_sections_workspace.dart';
import 'document_table_picker.dart';
import 'knowledge_account_fence.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_auth/firebase_auth.dart';

/// Holds a temporary snapshot; the caller must recheck account, edit permission
/// and controller text before applying the returned change.
class DocumentToolsResult {
  const DocumentToolsResult(this.text, this.selection);
  final String text;
  final TextSelection selection;
}

class DocumentToolsDialog extends StatefulWidget {
  const DocumentToolsDialog(
      {super.key,
      required this.source,
      required this.editable,
      required this.limit});
  final String source;
  final bool editable;
  final int limit;
  @override
  State<DocumentToolsDialog> createState() => _DocumentToolsDialogState();
}

class _DocumentToolsDialogState extends State<DocumentToolsDialog> {
  final query = TextEditingController(), replacement = TextEditingController();
  String? error;
  String headingQuery = '';
  int headingLimit = 50;
  int selected = 0;
  late final health = DocumentHealth.inspect(widget.source);
  bool showHealth = false;
  Future<void> sections() async {
    final account =
        Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid;
    final next = await showDialog<String>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: account,
            child: DocumentSectionsWorkspace(
                source: widget.source, limit: widget.limit, account: account)));
    if (mounted && next != null) {
      Navigator.pop(
          context,
          DocumentToolsResult(
              next, TextSelection.collapsed(offset: next.length)));
    }
  }

  Future<void> tables() async {
    final account =
        Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid;
    final next = await showDialog<String>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: account,
            child: DocumentTablePicker(
                source: widget.source, limit: widget.limit, account: account)));
    if (mounted && next != null) {
      Navigator.pop(
          context,
          DocumentToolsResult(
              next, TextSelection.collapsed(offset: next.length)));
    }
  }

  Future<void> batchReplace() async {
    final account =
        Firebase.apps.isEmpty ? null : FirebaseAuth.instance.currentUser?.uid;
    final result = await showDialog<String>(
        context: context,
        builder: (_) => KnowledgeAccountFence(
            account: account,
            child: DocumentBatchReplaceDialog(
                source: widget.source, limit: widget.limit)));
    if (mounted && result != null) {
      Navigator.pop(
          context,
          DocumentToolsResult(
              result, TextSelection.collapsed(offset: result.length)));
    }
  }

  late final outline = DocumentOutline.parse(widget.source);
  @override
  void dispose() {
    query.dispose();
    replacement.dispose();
    super.dispose();
  }

  void jump(int offset, int length) => Navigator.pop(
      context,
      DocumentToolsResult(widget.source,
          TextSelection(baseOffset: offset, extentOffset: offset + length)));
  Future<void> replace({int? offset}) async {
    try {
      final next = offset == null
          ? DocumentSearch.replaceAll(
              widget.source, query.text, replacement.text, limit: widget.limit)
          : DocumentSearch.replaceAt(
              widget.source, query.text, replacement.text, offset,
              limit: widget.limit);
      final count = offset == null
          ? DocumentSearch.offsets(widget.source, query.text).length
          : 1;
      final selectionEnd =
          offset == null ? next.length : offset + replacement.text.length;
      final yes = await showDialog<bool>(
          context: context,
          builder: (ctx) => AlertDialog(
                  title: const Text('تأكيد الاستبدال'),
                  content: Text('استبدال $count موضعًا داخل المسودة فقط؟'),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx, false),
                        child: const Text('إلغاء')),
                    FilledButton(
                        onPressed: () => Navigator.pop(ctx, true),
                        child: const Text('استبدال'))
                  ]));
      if (mounted && yes == true) {
        Navigator.pop(
            context,
            DocumentToolsResult(
                next, TextSelection.collapsed(offset: selectionEnd)));
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    final hits = DocumentSearch.offsets(widget.source, query.text);
    final headings = outline
        .where((h) =>
            h.title.toLowerCase().contains(headingQuery.trim().toLowerCase()))
        .toList(growable: false);
    final index = hits.isEmpty ? 0 : selected.clamp(0, hits.length - 1).toInt();
    return AlertDialog(
        title: const Text('أدوات المستند'),
        content: SizedBox(
            width: 580,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  Wrap(spacing: 8, children: [
                    Chip(label: Text('${health.stats.words} كلمة')),
                    Chip(label: Text('${health.stats.headings} عنوانًا')),
                    Chip(label: Text('${health.totalIssues} ملاحظة')),
                    OutlinedButton.icon(
                        onPressed: () =>
                            setState(() => showHealth = !showHealth),
                        icon: const Icon(Icons.fact_check_outlined),
                        label:
                            Text(showHealth ? 'إخفاء الفحص' : 'عرض فحص البنية'))
                  ]),
                  if (showHealth)
                    DocumentHealthPanel(
                        health: health, onJump: (offset) => jump(offset, 0)),
                  if (widget.editable)
                    OutlinedButton.icon(
                        onPressed: sections,
                        icon: const Icon(Icons.view_agenda_outlined),
                        label: const Text('تنظيم الأقسام والتكرار')),
                  if (widget.editable)
                    OutlinedButton.icon(
                        onPressed: tables,
                        icon: const Icon(Icons.table_chart_outlined),
                        label:
                            const Text('مصمم الجداول وتحكم الصفوف والأعمدة')),
                  if (widget.editable)
                    OutlinedButton.icon(
                        onPressed: batchReplace,
                        icon: const Icon(Icons.rule),
                        label: const Text('استبدال انتقائي لعدة مواضع')),
                  SizedBox(height: KnowledgeEditorDesign.space(context, 12)),
                  TextField(
                      controller: query,
                      maxLength: 300,
                      decoration: const InputDecoration(
                          labelText: 'بحث حرفي',
                          prefixIcon: Icon(Icons.search)),
                      onChanged: (_) => setState(() => selected = 0)),
                  Text(hits.isEmpty
                      ? 'لا توجد نتائج'
                      : '${index + 1} من ${hits.length}'),
                  HorizonFlow(spacing: 8, children: [
                    OutlinedButton(
                        onPressed: hits.isEmpty || index == 0
                            ? null
                            : () => setState(() => selected = index - 1),
                        child: const Text('السابق')),
                    OutlinedButton(
                        onPressed: hits.isEmpty || index == hits.length - 1
                            ? null
                            : () => setState(() => selected = index + 1),
                        child: const Text('التالي')),
                    FilledButton(
                        onPressed: hits.isEmpty
                            ? null
                            : () => jump(hits[index], query.text.length),
                        child: const Text('تحديد الموضع'))
                  ]),
                  if (widget.editable) ...[
                    const SizedBox(height: 8),
                    TextField(
                        controller: replacement,
                        maxLength: 1000,
                        decoration: const InputDecoration(
                            labelText: 'النص البديل (يمكن تركه فارغًا للحذف)')),
                    OutlinedButton.icon(
                        onPressed: hits.isEmpty ? null : () => replace(),
                        icon: const Icon(Icons.find_replace),
                        label: const Text('استبدال الكل بعد التأكيد')),
                    OutlinedButton.icon(
                        onPressed: hits.isEmpty
                            ? null
                            : () => replace(offset: hits[index]),
                        icon: const Icon(Icons.edit_outlined),
                        label: const Text('استبدال الموضع المحدد'))
                  ],
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  const Divider(),
                  Text('مخطط العناوين',
                      style: Theme.of(context).textTheme.titleMedium),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration: const InputDecoration(
                          labelText: 'بحث في العناوين',
                          prefixIcon: Icon(Icons.search)),
                      onChanged: (v) => setState(() {
                            headingQuery = v;
                            headingLimit = 50;
                          })),
                  Text(
                      'عرض ${headings.length < headingLimit ? headings.length : headingLimit} من ${headings.length} عنوانًا'),
                  if (headings.isEmpty)
                    const HorizonInlineEmpty('لا توجد عناوين مطابقة.'),
                  for (final h in headings.take(headingLimit))
                    ListTile(
                        dense: true,
                        contentPadding: EdgeInsetsDirectional.only(
                            start: (h.level - 1) * 8.0),
                        leading: Text('H${h.level}'),
                        title: Text(h.title,
                            maxLines: 2, overflow: TextOverflow.ellipsis),
                        onTap: () => jump(h.offset, 0)),
                  if (headings.length > headingLimit)
                    OutlinedButton(
                        onPressed: () => setState(() => headingLimit += 50),
                        child: const Text('عرض المزيد من العناوين')),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إغلاق'))
        ]);
  }
}
