import '../../../app/widgets/horizon_surfaces.dart';
import '../../../app/widgets/academy_dropdown.dart';
import '../../../core/knowledge/editor/document_preview_settings.dart';
import 'document_preview_controls.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/markdown_preview.dart';
import '../../../core/knowledge/editor/document_preview_index.dart';
import 'document_preview_block.dart';
import 'knowledge_editor_design.dart';

/// Paged, selectable Markdown view; it never executes code or loads URLs.
class DocumentPreviewPanel extends StatefulWidget {
  const DocumentPreviewPanel(
      {super.key, required this.source, this.pageSize = 30});
  final String source;
  final int pageSize;
  @override
  State<DocumentPreviewPanel> createState() => _DocumentPreviewPanelState();
}

class _DocumentPreviewPanelState extends State<DocumentPreviewPanel> {
  late List<MarkdownBlock> blocks;
  final search = TextEditingController();
  String query = '', kind = 'all';
  int page = 0;
  bool showSearch = false, showControls = false;
  late DocumentPreviewSettings settings =
      DocumentPreviewSettings(pageSize: widget.pageSize);
  int get size => settings.safePageSize;
  @override
  void initState() {
    super.initState();
    blocks = MarkdownPreview.parse(widget.source);
  }

  @override
  void didUpdateWidget(covariant DocumentPreviewPanel old) {
    super.didUpdateWidget(old);
    if (old.source != widget.source) {
      blocks = MarkdownPreview.parse(widget.source);
      page = 0;
    }
    if (old.pageSize != widget.pageSize) {
      settings = settings.copyWith(pageSize: widget.pageSize);
      page = 0;
    }
  }

  @override
  void dispose() {
    search.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context);
    if (blocks.isEmpty) {
      return const HorizonInlineEmpty('لا يوجد محتوى للمعاينة.');
    }
    final matches = DocumentPreviewIndex.find(blocks, query, kind),
        count = matches.isEmpty ? 1 : (matches.length + size - 1) ~/ size,
        index = page.clamp(0, count - 1).toInt();
    final headings = <int>[
      for (var i = 0; i < blocks.length; i++)
        if (blocks[i].kind == 'heading') i
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(
          spacing: 8,
          runSpacing: 4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Chip(
                avatar: const Icon(Icons.article_outlined, size: 18),
                label: Text('${blocks.length} كتلة')),
            Text('صفحة ${index + 1} من $count', style: t.textTheme.labelMedium),
            if (count > 1) ...[
              IconButton(
                  tooltip: 'السابق',
                  onPressed: index == 0
                      ? null
                      : () => setState(() => page = index - 1),
                  icon: const Icon(Icons.navigate_before)),
              IconButton(
                  tooltip: 'التالي',
                  onPressed: index + 1 >= count
                      ? null
                      : () => setState(() => page = index + 1),
                  icon: const Icon(Icons.navigate_next))
            ],
            IconButton(
                tooltip: 'بحث في المعاينة',
                onPressed: () => setState(() => showSearch = !showSearch),
                icon: const Icon(Icons.search)),
            IconButton(
                tooltip: 'ضبط القراءة',
                onPressed: () => setState(() => showControls = !showControls),
                icon: const Icon(Icons.tune))
          ]),
      if (showControls)
        DocumentPreviewControls(
            value: settings,
            onChanged: (v) => setState(() {
                  final offset = page * size;
                  settings = v;
                  page = offset ~/ size;
                })),
      if (showSearch) ...[
        TextField(
            controller: search,
            maxLength: 200,
            decoration: const InputDecoration(
                labelText: 'بحث في النص وخلايا الجداول',
                prefixIcon: Icon(Icons.search)),
            onChanged: (value) => setState(() {
                  query = value;
                  page = 0;
                })),
        Wrap(spacing: 6, runSpacing: 4, children: [
          for (final e in const {
            'all': 'الكل',
            'heading': 'العناوين',
            'table': 'الجداول',
            'code': 'الأكواد',
            'quote': 'الاقتباسات',
            'formula': 'المعادلات'
          }.entries)
            ChoiceChip(
                label: Text(e.value),
                selected: kind == e.key,
                onSelected: (_) => setState(() {
                      kind = e.key;
                      page = 0;
                    }))
        ]),
        if (headings.isNotEmpty)
          AcademyDropdownFormField<int>(
              key: ValueKey('jump:$index:$kind:$query'),
              isExpanded: true,
              initialValue: null,
              decoration: const InputDecoration(
                  labelText: 'انتقال إلى عنوان (أول 200 عنوان)'),
              items: [
                for (final i in headings.take(200))
                  DropdownMenuItem(
                      value: i,
                      child:
                          Text(blocks[i].text, overflow: TextOverflow.ellipsis))
              ],
              onChanged: (i) {
                if (i != null) {
                  setState(() {
                    search.clear();
                    query = '';
                    kind = 'all';
                    page = i ~/ size;
                  });
                }
              }),
        Text('النتائج: ${matches.length} من ${blocks.length} كتلة'),
      ],
      if (matches.isEmpty) const HorizonInlineEmpty('لا توجد نتائج مطابقة.'),
      for (final i in matches.skip(index * size).take(size))
        Padding(
            padding: EdgeInsets.symmetric(
                vertical: KnowledgeEditorDesign.space(context, 5) *
                    settings.safeSpacing),
            child: Theme(
                data: t.copyWith(
                    textTheme: t.textTheme
                        .apply(fontSizeFactor: settings.safeTextScale)),
                child: DocumentPreviewBlock(block: blocks[i]))),
      Text(
          'معاينة Markdown نصية؛ لا تُحمّل الصور أو الروابط ولا تُنفّذ الأكواد.',
          style: t.textTheme.labelSmall),
    ]);
  }
}
