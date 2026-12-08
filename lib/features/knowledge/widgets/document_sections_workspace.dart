import '../../../app/widgets/horizon_flow.dart';
import 'knowledge_editor_design.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/editor/document_section_operations.dart';
import 'document_preview_panel.dart';
import 'knowledge_account_fence.dart';

class DocumentSectionsWorkspace extends StatefulWidget {
  const DocumentSectionsWorkspace(
      {super.key,
      required this.source,
      required this.limit,
      required this.account});
  final String source;
  final int limit;
  final String? account;
  @override
  State<DocumentSectionsWorkspace> createState() =>
      _DocumentSectionsWorkspaceState();
}

class _DocumentSectionsWorkspaceState extends State<DocumentSectionsWorkspace> {
  DocumentSectionOperations? model;
  int level = 2;
  List<int> order = [];
  String? error, preview;
  final undo = <List<int>>[], redo = <List<int>>[];
  @override
  void initState() {
    super.initState();
    load(2);
  }

  void load(int value) {
    level = value;
    model = null;
    order = [];
    preview = null;
    undo.clear();
    redo.clear();
    try {
      model = DocumentSectionOperations.parse(widget.source, value);
      order = model!.sections.map((s) => s.id).toList();
      error = null;
    } on FormatException catch (e) {
      error = e.message;
    }
  }

  void change(VoidCallback edit) {
    setState(() {
      undo.add(List<int>.from(order));
      if (undo.length > 20) undo.removeAt(0);
      redo.clear();
      edit();
      preview = null;
      error = null;
    });
  }

  void move(int i, int j) => change(() {
        final id = order.removeAt(i);
        order.insert(j, id);
      });
  void back(bool forward) {
    final from = forward ? redo : undo, to = forward ? undo : redo;
    if (from.isEmpty) return;
    setState(() {
      to.add(List<int>.from(order));
      order = from.removeLast();
      preview = null;
      error = null;
    });
  }

  void review() {
    try {
      final text = model!.compose(order, limit: widget.limit);
      setState(() {
        preview = text;
        error = null;
      });
    } on FormatException catch (e) {
      setState(() => error = e.message);
    }
  }

  @override
  Widget build(BuildContext context) => AlertDialog(
          title: const Text('تنظيم أقسام المستند'),
          content: SizedBox(
              width: 720,
              child: SingleChildScrollView(
                  child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                    const Text(
                        'اختر مستوى عناوين متجانسًا. تُحفظ المقدمة، ويتحرك كل قسم مع نصه والعناوين التابعة له. الحذف والتكرار يطبقان على المسودة فقط.'),
                    Wrap(spacing: 6, children: [
                      for (var i = 1; i <= 6; i++)
                        ChoiceChip(
                            label: Text('H$i'),
                            selected: level == i,
                            onSelected: (_) => setState(() => load(i)))
                    ]),
                    if (model != null) ...[
                      HorizonFlow(spacing: 6, children: [
                        OutlinedButton.icon(
                            onPressed: undo.isEmpty ? null : () => back(false),
                            icon: const Icon(Icons.undo),
                            label: const Text('تراجع')),
                        OutlinedButton.icon(
                            onPressed: redo.isEmpty ? null : () => back(true),
                            icon: const Icon(Icons.redo),
                            label: const Text('إعادة')),
                        TextButton(
                            onPressed: () => setState(() => load(level)),
                            child: const Text('إعادة الأصل'))
                      ]),
                      for (var i = 0; i < order.length; i++)
                        Card(
                            child: Padding(
                                padding:
                                    KnowledgeEditorDesign.padding(context, 8),
                                child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.stretch,
                                    children: [
                                      Text(
                                          '${i + 1}. ${model!.sections[order[i]].title}',
                                          style: Theme.of(context)
                                              .textTheme
                                              .titleSmall),
                                      Text(
                                          '${model!.sections[order[i]].text.length} وحدة نصية'),
                                      Wrap(spacing: 4, children: [
                                        IconButton(
                                            tooltip: 'أعلى',
                                            onPressed: i == 0
                                                ? null
                                                : () => move(i, i - 1),
                                            icon:
                                                const Icon(Icons.arrow_upward)),
                                        IconButton(
                                            tooltip: 'أسفل',
                                            onPressed: i + 1 == order.length
                                                ? null
                                                : () => move(i, i + 1),
                                            icon: const Icon(
                                                Icons.arrow_downward)),
                                        IconButton(
                                            tooltip: 'تكرار',
                                            onPressed: order.length >= 100
                                                ? null
                                                : () => change(() => order
                                                    .insert(i + 1, order[i])),
                                            icon: const Icon(
                                                Icons.copy_outlined)),
                                        IconButton(
                                            tooltip: 'إزالة من المسودة',
                                            onPressed: () =>
                                                change(() => order.removeAt(i)),
                                            icon: const Icon(
                                                Icons.delete_outline))
                                      ])
                                    ]))),
                      FilledButton.icon(
                          onPressed: review,
                          icon: const Icon(Icons.preview_outlined),
                          label: const Text('معاينة الترتيب والتغييرات')),
                      if (preview != null) ...[
                        const Divider(),
                        Text(
                            'النتيجة: ${order.length} قسمًا (الأصل ${model!.sections.length})'),
                        DocumentPreviewPanel(source: preview!),
                        TextButton(
                            onPressed: () async {
                              await showDialog<void>(
                                  context: context,
                                  builder: (ctx) => KnowledgeAccountFence(
                                      account: widget.account,
                                      child: AlertDialog(
                                          title:
                                              const Text('النص الكامل للنتيجة'),
                                          content: SizedBox(
                                              width: 650,
                                              child: SingleChildScrollView(
                                                  child: SelectableText(
                                                      preview!))),
                                          actions: [
                                            TextButton(
                                                onPressed: () =>
                                                    Navigator.pop(ctx),
                                                child: const Text('رجوع'))
                                          ])));
                            },
                            child: const Text('عرض Markdown الكامل'))
                      ],
                    ],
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
                onPressed: preview == null
                    ? null
                    : () => Navigator.pop(context, preview),
                child: const Text('اعتماد على المسودة'))
          ]);
}
