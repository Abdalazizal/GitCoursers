import '../../../app/widgets/academy_design_metrics.dart';
import '../../../app/widgets/horizon_surfaces.dart';
import '../../../core/home/home_card_palette.dart';
import 'package:flutter/material.dart';
import '../../../core/home/home_layout.dart';

/// Read-only preview of layout metadata for a chosen viewport. This is not a
/// screenshot or a performance indicator, and contains no simulated results.
class HomeLayoutPreview extends StatelessWidget {
  const HomeLayoutPreview(
      {super.key, required this.preferences, required this.viewport});
  final Map<String, dynamic> preferences;
  final String viewport;

  static const _widths = <String, double>{
    'phone': 320,
    'tablet': 640,
    'desktop': 1040,
  };
  static const _labels = <String, String>{
    'phone': 'هاتف',
    'tablet': 'لوحي',
    'desktop': 'حاسوب',
  };

  @override
  Widget build(BuildContext context) {
    final selected = _widths.containsKey(viewport) ? viewport : 'phone';
    final effective = HomeLayout.forWidth(preferences, _widths[selected]!);
    final cards = HomeLayout.normalize(effective['layoutCards']);
    final cardWidth = effective['cardWidth'] is Map
        ? effective['cardWidth'] as Map
        : const {};
    final gradients = preferences['cardGradients'] is Map
        ? preferences['cardGradients'] as Map
        : const {};
    final shadows = preferences['cardShadows'] is Map
        ? preferences['cardShadows'] as Map
        : const {};
    final colors = effective['cardColors'] is Map
        ? effective['cardColors'] as Map
        : const {};
    final titles = effective['cardTitles'] is Map
        ? effective['cardTitles'] as Map
        : const {};
    final styles = effective['cardStyles'] is Map
        ? effective['cardStyles'] as Map
        : const {};
    final scales = effective['cardScale'] is Map
        ? effective['cardScale'] as Map
        : const {};
    final gap = (effective['layoutGap'] as num?)?.toDouble() ?? 12;
    final canvasWidth = _widths[selected]!;
    final rawColumns = (effective['layoutColumns'] as int?) ?? 0;
    final available = canvasWidth - 32;
    final columns = HomeLayout.columnsForWidth(available, rawColumns);
    final scheme = Theme.of(context).colorScheme;
    return Semantics(
      label: 'معاينة ${_labels[selected]}؛ ${cards.length} بطاقات ظاهرة',
      child: SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          child: Container(
              width: canvasWidth,
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                  color: scheme.surfaceContainerLow,
                  borderRadius: AcademyDesignMetrics.scaled(context, 20),
                  border: Border.all(color: scheme.outlineVariant)),
              child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('الرئيسية — ${_labels[selected]}',
                        style: Theme.of(context).textTheme.titleMedium),
                    const SizedBox(height: 10),
                    if (cards.isEmpty)
                      const HorizonInlineEmpty(
                          'لا توجد بطاقات ظاهرة في هذا التخطيط.'),
                    Wrap(spacing: gap, runSpacing: gap, children: [
                      for (final id in cards)
                        SizedBox(
                            width: HomeLayout.widthForCard(
                                id,
                                available,
                                columns,
                                gap,
                                HomeLayout.normalizeCardWidths(cardWidth)),
                            child: _previewCard(context, id, colors, titles,
                                styles, scales, gradients, shadows)),
                    ]),
                  ]))),
    );
  }

  Widget _previewCard(BuildContext context, String id, Map colors, Map titles,
      Map styles, Map scales, Map gradients, Map shadows) {
    final scheme = Theme.of(context).colorScheme;
    final rawHex = colors[id];
    final tint =
        rawHex is String && RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(rawHex)
            ? Color(int.parse('FF$rawHex', radix: 16))
            : scheme.primary;
    final scale = scales[id] is num ? (scales[id] as num).toDouble() : 1.0;
    final style = styles[id];
    return DecoratedBox(
      decoration: BoxDecoration(
          gradient: HomeCardPalette.gradient(
              tint: tint, intensity: (gradients[id] as num?)?.toDouble() ?? 0),
          boxShadow: HomeCardPalette.shadows(
              tint: tint, intensity: (shadows[id] as num?)?.toDouble() ?? 0),
          color: HomeCardPalette.background(
              tint: tint,
              customized: HomeCardPalette.customColor(rawHex) != null,
              style: style?.toString() ?? 'soft',
              brightness: Theme.of(context).brightness,
              surface: scheme.surface),
          border: Border.all(
              color: HomeCardPalette.border(
                  tint: tint,
                  customized: HomeCardPalette.customColor(rawHex) != null,
                  style: style?.toString() ?? 'soft')),
          borderRadius: AcademyDesignMetrics.scaled(context, 14)),
      child: Padding(
          padding: EdgeInsets.all(12 * scale),
          child: Row(children: [
            Icon(Icons.dashboard_outlined, size: 19, color: tint),
            const SizedBox(width: 8),
            Expanded(
                child: Text(
                    titles[id]?.toString() ?? HomeLayout.labels[id] ?? id,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: Theme.of(context).textTheme.labelMedium)),
          ])),
    );
  }
}
