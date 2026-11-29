import 'knowledge_editor_design.dart';
import 'package:flutter/material.dart';
import '../../../core/knowledge/knowledge_share_resolution_plan.dart';

class ShareResolutionConflictCard extends StatelessWidget {
  const ShareResolutionConflictCard(
      {super.key,
      required this.conflict,
      required this.choice,
      required this.onChoice});
  final ShareResolutionConflict conflict;
  final String? choice;
  final ValueChanged<String>? onChoice;
  static const labels = {
    'base': 'الأساس السابق',
    'local': 'المسودة المحلية',
    'cloud': 'المراجعة السحابية'
  };
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context), c = theme.colorScheme;
    return Card(
        child: Padding(
            padding: KnowledgeEditorDesign.padding(context, 12),
            child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(children: [
                    Icon(
                        choice == null
                            ? Icons.compare_arrows
                            : Icons.check_circle_outline,
                        color: choice == null ? c.error : c.primary),
                    const SizedBox(width: 8),
                    Expanded(
                        child: Text(
                            conflict.kind == 'title'
                                ? 'تعارض العنوان'
                                : 'منطقة المحتوى ${conflict.id.substring(5)} • الأسطر ${conflict.start + 1}–${conflict.end < conflict.start + 1 ? conflict.start + 1 : conflict.end}',
                            style: theme.textTheme.titleMedium)),
                  ]),
                  const SizedBox(height: 8),
                  LayoutBuilder(builder: (context, box) {
                    final tiles = [
                      for (final side in labels.keys) _side(context, side)
                    ];
                    return box.maxWidth >= 660
                        ? Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                                for (final tile in tiles)
                                  Expanded(
                                      child: Padding(
                                          padding: const EdgeInsets.all(3),
                                          child: tile))
                              ])
                        : Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: tiles);
                  }),
                ])));
  }

  Widget _side(BuildContext context, String side) {
    final theme = Theme.of(context),
        c = theme.colorScheme,
        selected = choice == side,
        text = conflict.content(side);
    return Padding(
        padding:
            EdgeInsets.only(bottom: KnowledgeEditorDesign.space(context, 6)),
        child: Material(
            color: selected ? c.primaryContainer : c.surfaceContainerLow,
            shape: RoundedRectangleBorder(
                borderRadius: KnowledgeEditorDesign.radius(context, 12),
                side:
                    BorderSide(color: selected ? c.primary : c.outlineVariant)),
            child: Padding(
                padding: KnowledgeEditorDesign.padding(context, 10),
                child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      ChoiceChip(
                          label: Text(labels[side]!),
                          selected: selected,
                          onSelected:
                              onChoice == null ? null : (_) => onChoice!(side)),
                      ConstrainedBox(
                          constraints: const BoxConstraints(maxHeight: 180),
                          child: SingleChildScrollView(
                              child: SelectableText(
                                  text.isEmpty ? '(نص فارغ أو حذف)' : text))),
                      Text('${text.length} وحدة نصية',
                          style: theme.textTheme.labelSmall),
                    ]))));
  }
}
