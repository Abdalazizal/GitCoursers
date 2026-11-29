import 'package:flutter/material.dart';
import '../foundation_design.dart';

/// Responsive metrics with a single column for narrow or large-text layouts.
class FoundationMetricGrid extends StatelessWidget {
  const FoundationMetricGrid({super.key, required this.metrics});
  final List<FoundationMetric> metrics;
  @override
  Widget build(BuildContext context) =>
      LayoutBuilder(builder: (context, constraints) {
        final largeText = MediaQuery.textScalerOf(context).scale(16) > 22;
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : MediaQuery.sizeOf(context).width;
        final columns = largeText || width < 540
            ? 1
            : width < 900
                ? 2
                : 3;
        final itemWidth = (width - (columns - 1) * 12) / columns;
        return Wrap(spacing: 12, runSpacing: 4, children: [
          for (final metric in metrics)
            SizedBox(width: itemWidth, child: metric),
        ]);
      });
}
