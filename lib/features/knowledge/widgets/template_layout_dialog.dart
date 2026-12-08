import '../../../app/widgets/horizon_flow.dart';
import '../../../app/widgets/discard_changes_guard.dart';
import 'package:flutter/services.dart';
import '../../../app/text_limits.dart';
import '../../../app/widgets/horizon_motion_list.dart';
import 'package:flutter/material.dart';
import 'knowledge_account_fence.dart';
import '../../../core/knowledge/editor/template_layout.dart';
import '../../../core/knowledge/editor/template_layout_history.dart';
import '../../../core/knowledge/editor/template_field_inspection.dart';
import 'template_sample_preview_dialog.dart';
import 'template_bulk_fields_dialog.dart';
import 'template_sections_dialog.dart';
import '../../../core/knowledge/editor/template_sections.dart';
import '../../../core/knowledge/editor/template_bulk_fields.dart';
import '../../../core/knowledge/knowledge_templates.dart';

class TemplateLayoutDialog extends StatefulWidget {
  const TemplateLayoutDialog(
      {super.key, required this.source, required this.limit, this.account});
  final String source;
  final int limit;
  final String? account;
  @override
  State<TemplateLayoutDialog> createState() => _LayoutState();
}

class _LayoutState extends State<TemplateLayoutDialog> {
  late String original = widget.source;
  final blocks = <TemplateLayoutBlock>[];
  int serial = 0;
  String? error;
  String fieldQuery = '';
  int fieldLimit = 50;
  final history = TemplateLayoutHistory();
  String compose() =>
      TemplateLayout.compose(original, blocks, limit: widget.limit);
  TemplateLayoutSnapshot snapshot() => TemplateLayoutSnapshot(original, blocks);
  void restore(TemplateLayoutSnapshot state) {
    original = state.original;
    blocks
      ..clear()
      ..addAll(state.blocks);
  }

  void update(VoidCallback fn) {
    setState(() {
      final before = snapshot();
      try {
        fn();
        compose();
        history.record(before);
        error = null;
      } on FormatException catch (e) {
        restore(before);
        error = e.message;
      }
    });
  }

  void undo() {
    setState(() {
      final state = history.undo(snapshot());
      if (state != null) restore(state);
      error = null;
    });
  }

  void redo() {
    setState(() {
      final state = history.redo(snapshot());
      if (state != null) restore(state);
      error = null;
    });
  }

  Future<void> sample() async {
    try {
      final full = compose();
      await showSettledDialog<void>(
          context: context,
          builder: (_) => KnowledgeAccountFence(
              account: widget.account,
              child: TemplateSamplePreviewDialog(
                  source: full, limit: widget.limit, account: widget.account)));
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> edit(int i) async {
    final b = blocks[i], c = TextEditingController(text: b.markdown);
    try {
      final next = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [c],
              child: KnowledgeAccountFence(
                  account: widget.account,
                  child: AlertDialog(
                      title: Text(b.title),
                      content: TextField(
                          controller: c, maxLength: widget.limit, maxLines: 8),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء')),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, c.text),
                            child: const Text('حفظ القسم'))
                      ]))));
      if (mounted && next != null && next.trim().isNotEmpty) {
        update(() => blocks[i] = TemplateLayoutBlock(b.id, b.title, next));
      }
    } finally {
      c.dispose();
    }
  }

  Future<void> rename(String old) async {
    final c = TextEditingController(text: old);
    try {
      final name = await showSettledDialog<String>(
          context: context,
          builder: (ctx) => DiscardChangesGuard(
              controllers: [c],
              child: KnowledgeAccountFence(
                  account: widget.account,
                  child: AlertDialog(
                      title: const Text('إعادة تسمية الحقل في جميع المواضع'),
                      content: TextField(controller: c, maxLength: 60),
                      actions: [
                        TextButton(
                            onPressed: () => Navigator.pop(ctx),
                            child: const Text('إلغاء')),
                        FilledButton(
                            onPressed: () => Navigator.pop(ctx, c.text),
                            child: const Text('تغيير'))
                      ]))));
      if (!mounted || name == null) return;
      try {
        final full = compose();
        TemplateLayout.rename(full, old, name, limit: widget.limit);
        String renamePart(String s) =>
            KnowledgeTemplates.placeholders(s).contains(old)
                ? TemplateLayout.rename(s, old, name, limit: widget.limit)
                : s;
        final next = renamePart(original),
            nextBlocks = blocks
                .map((b) =>
                    TemplateLayoutBlock(b.id, b.title, renamePart(b.markdown)))
                .toList();
        update(() {
          original = next;
          blocks
            ..clear()
            ..addAll(nextBlocks);
        });
      } on FormatException catch (e) {
        setState(() => error = e.message);
      }
    } finally {
      c.dispose();
    }
  }

  Future<void> bulkRename() async {
    try {
      final before = compose();
      final changes = await showSettledDialog<Map<String, String>>(
          context: context,
          builder: (_) => KnowledgeAccountFence(
              account: widget.account,
              child: TemplateBulkFieldsDialog(
                  source: before, limit: widget.limit)));
      if (!mounted || changes == null || compose() != before) return;
      final checked = TemplateBulkFields.validate(before, changes);
      final next = TemplateBulkFields.replacePart(original, checked);
      final nextBlocks = blocks
          .map((b) => TemplateLayoutBlock(b.id, b.title,
              TemplateBulkFields.replacePart(b.markdown, checked)))
          .toList();
      update(() {
        original = next;
        blocks
          ..clear()
          ..addAll(nextBlocks);
      });
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> reorderOriginal() async {
    try {
      final before = original, sections = TemplateSections.parse(before);
      final next = await showSettledDialog<String>(
          context: context,
          builder: (_) => KnowledgeAccountFence(
              account: widget.account,
              child: TemplateSectionsDialog(
                  sections: sections,
                  limit: widget.limit,
                  account: widget.account)));
      if (mounted && next != null && next != before && original == before) {
        update(() => original = next);
      }
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  Future<void> preview() async {
    try {
      final full = compose();
      final names = KnowledgeTemplates.placeholders(full);
      await showSettledDialog<void>(
          context: context,
          builder: (ctx) => KnowledgeAccountFence(
              account: widget.account,
              child: AlertDialog(
                  title: const Text('معاينة القالب قبل الاعتماد'),
                  content: SizedBox(
                      width: 600,
                      child: SingleChildScrollView(
                          child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                            Text(
                                'الحقول: ${names.length} • المحارف: ${full.length}'),
                            const SizedBox(height: 8),
                            SelectableText(full)
                          ]))),
                  actions: [
                    TextButton(
                        onPressed: () => Navigator.pop(ctx),
                        child: const Text('رجوع'))
                  ])));
    } on FormatException catch (e) {
      if (mounted) setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) {
    String full = '';
    try {
      full = compose();
    } on FormatException {/* error shown on preview or apply */}
    final counts = TemplateFieldInspection.occurrences(full);
    final fields = counts.keys
        .where((n) => n.toLowerCase().contains(fieldQuery.trim().toLowerCase()))
        .toList();
    return AlertDialog(
        title: const Text('مصمم القالب بالأقسام'),
        content: SizedBox(
            width: 650,
            child: SingleChildScrollView(
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    mainAxisSize: MainAxisSize.min,
                    children: [
                  const Text(
                      'أضف أقسامًا ورتبها بعد النص الأصلي. لا يتغير القالب المحفوظ حتى تعتمد المسودة وتحفظها من المحرر.'),
                  OutlinedButton.icon(
                      onPressed: original.isEmpty ? null : reorderOriginal,
                      icon: const Icon(Icons.reorder),
                      label: const Text('ترتيب الأقسام الأصلية')),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final e in TemplateLayout.blocks.entries)
                      ActionChip(
                          avatar: const Icon(Icons.add, size: 18),
                          label: Text(e.key),
                          onPressed: blocks.length >= 40
                              ? null
                              : () => update(() => blocks.add(
                                  TemplateLayoutBlock(
                                      ++serial, e.key, e.value))))
                  ]),
                  const Divider(),
                  Text('الأقسام المضافة: ${blocks.length} / 40'),
                  HorizonFlow(spacing: 8, children: [
                    OutlinedButton.icon(
                        onPressed: history.canUndo ? undo : null,
                        icon: const Icon(Icons.undo),
                        label: const Text('تراجع')),
                    OutlinedButton.icon(
                        onPressed: history.canRedo ? redo : null,
                        icon: const Icon(Icons.redo),
                        label: const Text('إعادة'))
                  ]),
                  for (var i = 0; i < blocks.length; i++)
                    Card(
                        key: ValueKey(blocks[i].id),
                        child: Column(children: [
                          ListTile(
                              title: Text(blocks[i].title),
                              subtitle: Text(blocks[i].markdown,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis)),
                          Wrap(children: [
                            IconButton(
                                tooltip: 'أعلى',
                                onPressed: i == 0
                                    ? null
                                    : () => update(() {
                                          final b = blocks.removeAt(i);
                                          blocks.insert(i - 1, b);
                                        }),
                                icon: const Icon(Icons.arrow_upward)),
                            IconButton(
                                tooltip: 'أسفل',
                                onPressed: i == blocks.length - 1
                                    ? null
                                    : () => update(() {
                                          final b = blocks.removeAt(i);
                                          blocks.insert(i + 1, b);
                                        }),
                                icon: const Icon(Icons.arrow_downward)),
                            IconButton(
                                tooltip: 'تعديل',
                                onPressed: () => edit(i),
                                icon: const Icon(Icons.edit_outlined)),
                            IconButton(
                                tooltip: 'تكرار القسم',
                                onPressed: blocks.length >= 40
                                    ? null
                                    : () => update(() => blocks.insert(
                                        i + 1,
                                        TemplateLayoutBlock(
                                            ++serial,
                                            blocks[i].title,
                                            blocks[i].markdown))),
                                icon: const Icon(Icons.copy_outlined)),
                            IconButton(
                                tooltip: 'إزالة القسم المضاف',
                                onPressed: () =>
                                    update(() => blocks.removeAt(i)),
                                icon: const Icon(Icons.delete_outline))
                          ])
                        ])),
                  const Divider(),
                  Text('حقول القالب (${counts.length})'),
                  TextField(
                      inputFormatters: [
                        LengthLimitingTextInputFormatter(TextLimits.short)
                      ],
                      decoration:
                          const InputDecoration(labelText: 'البحث في الحقول'),
                      onChanged: (v) => setState(() {
                            fieldQuery = v;
                            fieldLimit = 50;
                          })),
                  for (final f in fields.take(fieldLimit))
                    ListTile(
                        title: Text(f),
                        subtitle: Text('${counts[f]} موضع'),
                        trailing: IconButton(
                            tooltip: 'إعادة تسمية الحقل',
                            onPressed: () => rename(f),
                            icon: const Icon(Icons.edit_outlined))),
                  if (fields.length > fieldLimit)
                    TextButton(
                        onPressed: () => setState(() => fieldLimit += 50),
                        child:
                            Text('عرض المزيد (${fields.length - fieldLimit})')),
                  OutlinedButton.icon(
                      onPressed: counts.isEmpty ? null : bulkRename,
                      icon: const Icon(Icons.edit_note),
                      label: const Text('إعادة تسمية جماعية للحقول')),
                  OutlinedButton.icon(
                      onPressed: sample,
                      icon: const Icon(Icons.science_outlined),
                      label: const Text('اختبار تعبئة الحقول')),
                  OutlinedButton.icon(
                      onPressed: preview,
                      icon: const Icon(Icons.preview_outlined),
                      label: const Text('معاينة Markdown كاملة')),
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
              onPressed: () {
                try {
                  Navigator.pop(context, compose());
                } on FormatException catch (e) {
                  setState(() => error = e.message);
                }
              },
              child: const Text('تطبيق على المسودة'))
        ]);
  }
}
