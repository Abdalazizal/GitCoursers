import 'academy_design_metrics.dart';
import 'package:flutter/material.dart';

/// Reusable compact, RTL-aware control strip for filters and primary actions.
/// Wrap avoids horizontal overflow when window sizes and text scaling change.
class AcademyActionToolbar extends StatelessWidget {
  const AcademyActionToolbar(
      {super.key,
      required this.children,
      this.spacing = 8,
      this.padding = const EdgeInsets.all(10)});

  final List<Widget> children;
  final double spacing;
  final EdgeInsetsGeometry padding;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      padding: padding,
      decoration: BoxDecoration(
        color: scheme.primary.withValues(
            alpha:
                Theme.of(context).brightness == Brightness.dark ? .10 : .035),
        borderRadius: AcademyDesignMetrics.borderRadius(context),
        border: Border.all(color: scheme.outlineVariant.withValues(alpha: .55)),
      ),
      child: Wrap(
        spacing: spacing,
        runSpacing: 8,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: children,
      ),
    );
  }
}
