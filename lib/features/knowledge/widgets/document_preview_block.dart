import 'knowledge_editor_design.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/markdown_preview.dart';

class DocumentPreviewBlock extends StatelessWidget {
  const DocumentPreviewBlock({super.key, required this.block});
  final MarkdownBlock block;
  Widget rich(BuildContext context, String text,
      {TextStyle? style, TextAlign? textAlign}) {
    final c = Theme.of(context).colorScheme;
    return SelectableText.rich(
        TextSpan(
            style: style ?? Theme.of(context).textTheme.bodyMedium,
            children: [
              for (final span in MarkdownPreview.inline(text))
                TextSpan(
                    text: span.text,
                    style: TextStyle(
                        fontWeight: span.bold ? FontWeight.bold : null,
                        fontStyle: span.italic ? FontStyle.italic : null,
                        fontFamily: span.code ? 'monospace' : null,
                        backgroundColor:
                            span.code ? c.surfaceContainerHighest : null))
            ]),
        textAlign: textAlign);
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context), c = t.colorScheme;
    switch (block.kind) {
      case 'heading':
        return Semantics(
            header: true,
            child: Padding(
                padding: const EdgeInsets.only(top: 8, bottom: 4),
                child: rich(context, block.text,
                    style: (block.level <= 2
                            ? t.textTheme.titleLarge
                            : t.textTheme.titleMedium)
                        ?.copyWith(
                            fontWeight: FontWeight.bold, color: c.onSurface))));
      case 'bullet':
        return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(
              block.text.startsWith('[x] ')
                  ? Icons.check_box_outlined
                  : block.text.startsWith('[ ] ')
                      ? Icons.check_box_outline_blank
                      : Icons.circle,
              size: 15,
              color: c.primary),
          const SizedBox(width: 8),
          Expanded(
              child: rich(
                  context,
                  block.text.startsWith('[x] ') || block.text.startsWith('[ ] ')
                      ? block.text.substring(4)
                      : block.text))
        ]);
      case 'quote':
        return DecoratedBox(
            decoration: BoxDecoration(
                color: c.surfaceContainerLow,
                border: BorderDirectional(
                    start: BorderSide(color: c.primary, width: 3))),
            child: Padding(
                padding: KnowledgeEditorDesign.padding(context, 10),
                child: rich(context, block.text,
                    style: t.textTheme.bodyMedium
                        ?.copyWith(fontStyle: FontStyle.italic))));
      case 'code':
      case 'formula':
        return Container(
            width: double.infinity,
            padding: KnowledgeEditorDesign.padding(context, 12),
            decoration: BoxDecoration(
                color: c.surfaceContainerHighest,
                borderRadius: KnowledgeEditorDesign.radius(context, 10)),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Text(
                      block.kind == 'code'
                          ? 'كود — عرض نصي'
                          : 'معادلة — عرض نصي',
                      style: t.textTheme.labelSmall),
                  const SizedBox(height: 6),
                  SelectableText(block.text,
                      style: t.textTheme.bodyMedium?.copyWith(
                          fontFamily: 'monospace', color: c.onSurface))
                ]));
      case 'table':
        return _table(context);
      case 'rule':
        return const Divider();
      default:
        return rich(context, block.text);
    }
  }

  Widget _table(BuildContext context) {
    if (block.rows.isEmpty) return const SizedBox.shrink();
    final t = Theme.of(context), c = t.colorScheme;
    final total =
            block.rows.fold<int>(0, (m, r) => r.length > m ? r.length : m),
        width = total.clamp(1, 20).toInt(),
        rows = block.rows.take(50).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Table(
              border: TableBorder.all(color: c.outlineVariant),
              defaultColumnWidth: FixedColumnWidth(140.0 *
                  ((t.textTheme.bodyMedium?.fontSize ?? 14) / 14)
                      .clamp(.85, 1.5)
                      .toDouble()),
              children: [
                for (var i = 0; i < rows.length; i++)
                  TableRow(
                      decoration: BoxDecoration(
                          color: i == 0
                              ? c.primaryContainer
                              : i.isEven
                                  ? c.surfaceContainerLow
                                  : c.surface),
                      children: [
                        for (var col = 0; col < width; col++)
                          Padding(
                              padding:
                                  KnowledgeEditorDesign.padding(context, 8),
                              child: rich(context,
                                  col < rows[i].length ? rows[i][col] : '',
                                  style: i == 0 ? t.textTheme.labelLarge : null,
                                  textAlign: col < block.alignment.length
                                      ? switch (block.alignment[col]) {
                                          'left' => TextAlign.left,
                                          'center' => TextAlign.center,
                                          'right' => TextAlign.right,
                                          _ => TextAlign.start
                                        }
                                      : TextAlign.start))
                      ])
              ])),
      if (total > width || block.rows.length > rows.length)
        Text(
            'معاينة الجدول محدودة إلى 50 صفًا و20 عمودًا؛ النص الكامل محفوظ في المحرر.',
            style: t.textTheme.labelSmall)
    ]);
  }
}
