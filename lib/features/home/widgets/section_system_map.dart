import '../../../app/widgets/academy_card.dart';
import 'package:flutter/material.dart';
import '../../../core/catalog/catalog_visuals.dart';
import '../../../core/catalog/catalog_help.dart';
import '../../../app/widgets/timed_tooltip.dart';

/// Expandable, data-backed map of an existing section's systems.
/// It visualizes actual catalog children and never fabricates learner progress.
class SectionSystemMap extends StatelessWidget {
  const SectionSystemMap(
      {super.key,
      required this.section,
      required this.children,
      required this.onOpen});
  final Map<String, dynamic> section;
  final List<Map<String, dynamic>> children;
  final void Function(Map<String, dynamic>) onOpen;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final accent = CatalogVisuals.sectionColor(section);
    return AcademyCard(
      margin: const EdgeInsets.symmetric(vertical: 5),
      child: ExpansionTile(
        key: ValueKey('catalog-system-map-${section['id']}'),
        initiallyExpanded: false,
        leading: Icon(Icons.account_tree_outlined, color: accent),
        title: Text('خريطة الأنظمة داخل ${section['title']}',
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        subtitle:
            Text('${children.length} نظام متاح · اضغط لعرض المخطط التفاعلي'),
        childrenPadding: const EdgeInsets.fromLTRB(12, 4, 12, 18),
        children: [
          Text(
              'يعرض هذا المخطط أنظمة القسم الموجودة في فهرسك فقط، وليس نسبة إنجازك.',
              style: theme.textTheme.bodySmall),
          const SizedBox(height: 12),
          LayoutBuilder(builder: (context, box) {
            final wide = box.maxWidth >= 680;
            final width = wide ? (box.maxWidth - 12) / 2 : box.maxWidth;
            return Wrap(spacing: 12, runSpacing: 10, children: [
              for (final child in children)
                SizedBox(
                    width: width,
                    child: TimedTooltip(
                        message: CatalogHelp.forEntry(child),
                        waitDuration: const Duration(milliseconds: 350),
                        child: OutlinedButton.icon(
                          onPressed: () => onOpen(child),
                          icon: Icon(
                              CatalogVisuals.forEntry(child,
                                  parentId: section['id']?.toString()),
                              color: accent),
                          label: Align(
                              alignment: AlignmentDirectional.centerStart,
                              child: Text(child['title']?.toString() ?? 'نظام',
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis)),
                        ))),
            ]);
          }),
        ],
      ),
    );
  }
}
