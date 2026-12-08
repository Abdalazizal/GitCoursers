import '../../../app/widgets/horizon_flow.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_replacement_plan.dart';
import 'document_preview_panel.dart';
import 'knowledge_editor_design.dart';

class DocumentBatchReplaceDialog extends StatefulWidget {
  const DocumentBatchReplaceDialog(
      {super.key, required this.source, required this.limit});
  final String source;
  final int limit;
  @override
  State<DocumentBatchReplaceDialog> createState() => _ReplaceState();
}

class _ReplaceState extends State<DocumentBatchReplaceDialog> {
  final query = TextEditingController(), replacement = TextEditingController();
  DocumentReplacementPlan? plan;
  final selected = <int>{};
  String? result, error;
  int page = 0;
  bool confirmed = false;
  @override
  void dispose() {
    query.dispose();
    replacement.dispose();
    super.dispose();
  }

  void invalidate() {
    result = null;
    confirmed = false;
    error = null;
  }

  void search() {
    try {
      final next = DocumentReplacementPlan.build(widget.source, query.text);
      setState(() {
        plan = next;
        selected.clear();
        page = 0;
        invalidate();
      });
    } on FormatException catch (e) {
      setState(() {
        plan = null;
        selected.clear();
        invalidate();
        error = e.message;
      });
    }
  }

  void preview() {
    try {
      final next = plan!.apply(selected, replacement.text, limit: widget.limit);
      setState(() {
        result = next;
        confirmed = false;
        error = null;
      });
    } on FormatException catch (e) {
      setState(() {
        result = null;
        confirmed = false;
        error = e.message;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final hits = plan?.hits ?? <DocumentReplacementHit>[],
        pages = hits.isEmpty ? 1 : (hits.length + 14) ~/ 15,
        current = page.clamp(0, pages - 1).toInt(),
        visible = hits.skip(current * 15).take(15).toList();
    return AlertDialog(
        title: const Text('استبدال انتقائي متعدد المواضع'),
        content: SizedBox(
            width: 700,
            child: SingleChildScrollView(
                child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                  const Text(
                      'اختر كل موضع على حدة من نسخة المسودة الحالية. الاستبدال حرفي؛ لن يتغير النص غير المحدد.'),
                  TextField(
                      controller: query,
                      maxLength: DocumentReplacementPlan.maxQuery,
                      decoration:
                          const InputDecoration(labelText: 'عبارة البحث'),
                      onChanged: (_) => setState(() {
                            plan = null;
                            selected.clear();
                            invalidate();
                          })),
                  TextField(
                      controller: replacement,
                      maxLength: DocumentReplacementPlan.maxReplacement,
                      maxLines: 2,
                      decoration:
                          const InputDecoration(labelText: 'النص البديل'),
                      onChanged: (_) => setState(invalidate)),
                  OutlinedButton.icon(
                      onPressed: query.text.isEmpty ? null : search,
                      icon: const Icon(Icons.search),
                      label: const Text('فحص المواضع')),
                  if (plan != null) ...[
                    Text('${selected.length} محددة من ${hits.length} نتيجة'),
                    HorizonFlow(
                        spacing: KnowledgeEditorDesign.space(context, 8),
                        runSpacing: 4,
                        children: [
                          OutlinedButton(
                              onPressed: visible.isEmpty
                                  ? null
                                  : () => setState(() {
                                        selected.addAll(
                                            visible.map((h) => h.offset));
                                        invalidate();
                                      }),
                              child: const Text('تحديد الصفحة')),
                          OutlinedButton(
                              onPressed: hits.isEmpty
                                  ? null
                                  : () => setState(() {
                                        selected
                                            .addAll(hits.map((h) => h.offset));
                                        invalidate();
                                      }),
                              child: const Text('تحديد الكل')),
                          TextButton(
                              onPressed: selected.isEmpty
                                  ? null
                                  : () => setState(() {
                                        selected.clear();
                                        invalidate();
                                      }),
                              child: const Text('إلغاء التحديد'))
                        ]),
                    for (final h in visible)
                      CheckboxListTile(
                          value: selected.contains(h.offset),
                          title:
                              Text('السطر ${h.line} • الموضع ${h.offset + 1}'),
                          subtitle: Text.rich(TextSpan(children: [
                            TextSpan(text: h.before),
                            TextSpan(
                                text: h.match,
                                style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    backgroundColor: Theme.of(context)
                                        .colorScheme
                                        .secondaryContainer)),
                            TextSpan(text: h.after)
                          ])),
                          onChanged: (v) => setState(() {
                                if (v == true) {
                                  selected.add(h.offset);
                                } else {
                                  selected.remove(h.offset);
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
                    OutlinedButton.icon(
                        onPressed: selected.isEmpty ? null : preview,
                        icon: const Icon(Icons.preview_outlined),
                        label: const Text('معاينة النتيجة'))
                  ],
                  if (error != null)
                    Text(error!,
                        style: TextStyle(
                            color: Theme.of(context).colorScheme.error)),
                  if (result != null) ...[
                    Text('النتيجة: ${result!.length} حرفًا'),
                    DocumentPreviewPanel(
                        key: ValueKey(result), source: result!),
                    CheckboxListTile(
                        value: confirmed,
                        onChanged: (v) => setState(() => confirmed = v == true),
                        title:
                            const Text('اعتماد التغييرات المحددة على المسودة'))
                  ]
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: result != null && confirmed
                  ? () => Navigator.pop(context, result)
                  : null,
              child: const Text('تطبيق'))
        ]);
  }
}
