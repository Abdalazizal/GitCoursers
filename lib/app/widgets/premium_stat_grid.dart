import 'package:flutter/material.dart';
import '../horizon_theme_extension.dart';
import '../institution_surface_metrics.dart';

/// Color-coded metrics for library, knowledge studio and further specialist
/// dashboards. Counts are passed from validated local records, never invented.
class PremiumStat {
  const PremiumStat(
      {required this.label, required this.count, required this.icon});
  final String label;
  final int count;
  final IconData icon;
}

class PremiumStatGrid extends StatelessWidget {
  const PremiumStatGrid(
      {super.key, required this.items, this.onSelected, this.compact = false});
  final List<PremiumStat> items;
  final ValueChanged<int>? onSelected;
  final bool compact;
  @override
  Widget build(BuildContext context) {
    if (items.isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final metrics = InstitutionSurfaceMetrics.of(context, legacyRadius: 19);
    final ext = HorizonThemeExtension.of(context);
    final colors = [
      ext.accent,
      theme.colorScheme.primary,
      theme.colorScheme.tertiary,
      theme.colorScheme.secondary
    ];
    // Enlarged system text needs wider tiles: choose the column count from
    // the width available per unit of text scale (as HorizonResponsiveDesign
    // does), so 2x text on a phone collapses to one column instead of
    // clipping labels. Normal text size is unaffected.
    final textScale =
        MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 3.0).toDouble();
    return LayoutBuilder(builder: (context, constraints) {
      final width = constraints.maxWidth;
      final effective = width / textScale;
      // Reference mobile cards appear in a compact two-up grid, not a
      // four-row list. Only truly tiny layouts fall back to a single tile.
      final columns = effective < 315
          ? 1
          : compact
              ? (effective >= 830
                  ? 4
                  : effective >= 540
                      ? 3
                      : 2)
              : effective >= 1120
                  ? 4
                  : effective >= 780
                      ? 3
                      : 2;
      final spacing = metrics.gap;
      final tileWidth = (width - (columns - 1) * spacing) / columns;
      return Wrap(spacing: spacing, runSpacing: spacing, children: [
        for (var i = 0; i < items.length; i++)
          Semantics(
              button: onSelected != null,
              label: '${items[i].label}: ${items[i].count}',
              child: InkWell(
                onTap: onSelected == null ? null : () => onSelected!(i),
                borderRadius: BorderRadius.circular(metrics.radius),
                child: Container(
                    width: tileWidth,
                    constraints: const BoxConstraints(minHeight: 85),
                    padding: EdgeInsets.all(metrics.padding),
                    decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(metrics.radius),
                        border: Border.all(
                            color: colors[i % colors.length]
                                .withValues(alpha: .42)),
                        gradient: LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [
                              Color.lerp(
                                  theme.cardTheme.color ??
                                      theme.colorScheme.surface,
                                  colors[i % colors.length],
                                  .18)!,
                              theme.cardTheme.color ?? theme.colorScheme.surface
                            ]),
                        boxShadow: [
                          if (!metrics.snow)
                            BoxShadow(
                                color: colors[i % colors.length]
                                    .withValues(alpha: .10),
                                blurRadius: 15,
                                offset: const Offset(0, 6))
                        ]),
                    child: tileWidth < 190
                        ? Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: [
                                Icon(items[i].icon,
                                    color: colors[i % colors.length], size: 23),
                                const SizedBox(height: 8),
                                FittedBox(
                                    fit: BoxFit.scaleDown,
                                    alignment: AlignmentDirectional.centerStart,
                                    child: Text('${items[i].count}',
                                        style: theme.textTheme.headlineSmall
                                            ?.copyWith(
                                                fontWeight: FontWeight.w900))),
                                Text(items[i].label,
                                    style: theme.textTheme.labelSmall,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis),
                              ])
                        : Row(children: [
                            Container(
                                padding: const EdgeInsets.all(8),
                                decoration: BoxDecoration(
                                    borderRadius: BorderRadius.circular(
                                        metrics.snow ? metrics.iconRadius : 12),
                                    color: colors[i % colors.length]
                                        .withValues(alpha: .13)),
                                child: Icon(items[i].icon,
                                    color: colors[i % colors.length])),
                            const SizedBox(width: 10),
                            Expanded(
                                child: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                  Text('${items[i].count}',
                                      style: theme.textTheme.headlineSmall
                                          ?.copyWith(
                                              fontWeight: FontWeight.w900)),
                                  Text(items[i].label,
                                      style: theme.textTheme.labelSmall,
                                      overflow: TextOverflow.ellipsis,
                                      maxLines: 2),
                                ])),
                          ])),
              )),
      ]);
    });
  }
}

class PremiumCategoryCount {
  const PremiumCategoryCount({required this.title, required this.count});
  final String title;
  final int count;
}

/// Accessible, real data-backed distribution (horizontal bar chart). Shows
/// no misleading percentage when the total is zero.
class PremiumDistributionChart extends StatelessWidget {
  const PremiumDistributionChart(
      {super.key,
      required this.title,
      required this.categories,
      this.emptyMessage = 'لم تُضف مواد بعد',
      this.onCategorySelected});
  final String title;
  final List<PremiumCategoryCount> categories;
  final String emptyMessage;
  final ValueChanged<int>? onCategorySelected;
  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final metrics = InstitutionSurfaceMetrics.of(context,
        legacyRadius: 22, legacyPadding: 18);
    final ext = HorizonThemeExtension.of(context);
    final total = categories.fold<int>(0, (sum, item) => sum + item.count);
    final colors = [
      theme.colorScheme.primary,
      ext.accent,
      theme.colorScheme.tertiary,
      theme.colorScheme.secondary
    ];
    return Container(
      padding: EdgeInsets.all(metrics.padding),
      decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(metrics.radius),
          color: theme.cardTheme.color ?? theme.colorScheme.surface,
          border: Border.all(color: ext.accent.withValues(alpha: .27))),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title,
            style: theme.textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 12),
        if (total == 0) Text(emptyMessage, style: theme.textTheme.bodySmall),
        if (total > 0) ...[
          for (var i = 0; i < categories.length; i++)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 5),
              child: Semantics(
                  button: onCategorySelected != null,
                  label: '${categories[i].title}: ${categories[i].count} عناصر',
                  child: InkWell(
                      onTap: onCategorySelected == null
                          ? null
                          : () => onCategorySelected!(i),
                      child: Row(children: [
                        SizedBox(
                            width: 95,
                            child: Text(categories[i].title,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: theme.textTheme.bodySmall)),
                        Expanded(
                            child: ClipRRect(
                                borderRadius: BorderRadius.circular(8),
                                child: LinearProgressIndicator(
                                    value: categories[i].count / total,
                                    minHeight: 10,
                                    color: colors[i % colors.length],
                                    backgroundColor: colors[i % colors.length]
                                        .withValues(alpha: .1)))),
                        const SizedBox(width: 10),
                        SizedBox(
                            width: 32,
                            child: Text('${categories[i].count}',
                                textAlign: TextAlign.end,
                                style: theme.textTheme.labelMedium)),
                      ]))),
            ),
        ],
      ]),
    );
  }
}
