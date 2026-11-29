import 'package:flutter/material.dart';
import '../../../core/knowledge/knowledge_restore_preview.dart';
import '../../../core/knowledge/editor/document_line_difference.dart';
import 'knowledge_editor_design.dart';
import 'document_preview_panel.dart';

class ShareRestoreDialog extends StatefulWidget {
  const ShareRestoreDialog({super.key, required this.plan});
  final KnowledgeRestorePreview plan;
  @override
  State<ShareRestoreDialog> createState() => _ShareRestoreState();
}

class _ShareRestoreState extends State<ShareRestoreDialog> {
  bool confirmed = false;
  int tab = 0, page = 0;
  late final diff = DocumentLineDifference.compare(
      widget.plan.current.markdown, widget.plan.proposed.markdown);
  @override
  Widget build(BuildContext context) {
    final p = widget.plan, scheme = Theme.of(context).colorScheme;
    final pages = diff.changes.isEmpty ? 1 : (diff.changes.length + 19) ~/ 20;
    return AlertDialog(
        title: const Text('مراجعة استعادة مستند مشترك'),
        content: SizedBox(
            width: 660,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  Text(
                      'المراجعة الحالية ${p.current.revision} • المصدر ${p.sourceRevision} • النتيجة ${p.proposed.revision}'),
                  Text(p.unchanged
                      ? 'المحتوى مطابق؛ سيُسجل إيصال دون إنشاء مراجعة.'
                      : 'ستُحفظ النسخة الحالية في التاريخ وتُنشأ مراجعة جديدة. لن تُغيّر صلاحيات المشاركة.'),
                  if (p.current.title != p.proposed.title) ...[
                    Text('العنوان الحالي: ${p.current.title}'),
                    Text('العنوان المستعاد: ${p.proposed.title}')
                  ],
                  Wrap(
                      spacing: KnowledgeEditorDesign.space(context, 8),
                      children: [
                        for (final entry in const {
                          0: 'الفروق',
                          1: 'الحالية',
                          2: 'المستعادة'
                        }.entries)
                          ChoiceChip(
                              label: Text(entry.value),
                              selected: tab == entry.key,
                              onSelected: (_) =>
                                  setState(() => tab = entry.key))
                      ]),
                  if (tab == 0) ...[
                    if (diff.truncated)
                      const Text(
                          'عرض مختصر للفروق الكبيرة؛ راجع النصين كاملين قبل الاعتماد.'),
                    Text(
                        'أسطر بداية مشتركة ${diff.commonPrefix} • نهاية مشتركة ${diff.commonSuffix}'),
                    for (final c in diff.changes.skip(page * 20).take(20))
                      Padding(
                          padding: KnowledgeEditorDesign.padding(context, 4),
                          child: DecoratedBox(
                              decoration: BoxDecoration(
                                  color: c.kind == 'cloud'
                                      ? scheme.errorContainer
                                      : c.kind == 'local'
                                          ? scheme.primaryContainer
                                          : scheme.surfaceContainerLow,
                                  borderRadius:
                                      KnowledgeEditorDesign.radius(context, 8)),
                              child: Padding(
                                  padding:
                                      KnowledgeEditorDesign.padding(context, 8),
                                  child: SelectableText(
                                      '${c.kind == 'cloud' ? '− ' : c.kind == 'local' ? '+ ' : '  '}${c.text}')))),
                    Row(children: [
                      IconButton(
                          tooltip: 'الصفحة السابقة',
                          onPressed:
                              page == 0 ? null : () => setState(() => page--),
                          icon: const Icon(Icons.chevron_right)),
                      Expanded(
                          child: Text('${page + 1} / $pages',
                              textAlign: TextAlign.center)),
                      IconButton(
                          tooltip: 'الصفحة التالية',
                          onPressed: page + 1 >= pages
                              ? null
                              : () => setState(() => page++),
                          icon: const Icon(Icons.chevron_left))
                    ])
                  ] else
                    DocumentPreviewPanel(
                        key: ValueKey(tab),
                        source: tab == 1
                            ? p.current.markdown
                            : p.proposed.markdown),
                  CheckboxListTile(
                      value: confirmed,
                      onChanged: (v) => setState(() => confirmed = v == true),
                      title: const Text('راجعت النتيجة وأوافق على اعتمادها.')),
                ]))),
        actions: [
          TextButton(
              onPressed: () => Navigator.pop(context, false),
              child: const Text('إلغاء')),
          FilledButton(
              onPressed: confirmed ? () => Navigator.pop(context, true) : null,
              child: const Text('اعتماد الاستعادة'))
        ]);
  }
}
