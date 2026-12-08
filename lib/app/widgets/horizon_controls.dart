import 'package:flutter/material.dart';

import 'academy_design_metrics.dart';

/// The face of a menu button in a filter row (V6.207 phase 7): looks like
/// an outlined control with an icon, the current choice and a down arrow,
/// and fills the cell it is given. Used as the `child` of a
/// [PopupMenuButton], which handles the tap. Replaces chips whose label
/// ended with a «▼» character that some fonts cannot draw.
class HorizonMenuFace extends StatelessWidget {
  const HorizonMenuFace(
      {super.key,
      required this.icon,
      required this.label,
      this.active = false});

  final IconData icon;
  final String label;

  /// Highlights the face when its menu holds a filter that is in use.
  final bool active;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final color = active ? scheme.primary : scheme.onSurface;
    return Container(
      constraints: const BoxConstraints(minHeight: 44),
      padding: const EdgeInsetsDirectional.only(start: 14, end: 8),
      decoration: BoxDecoration(
          color: active
              ? scheme.primary.withValues(alpha: .08)
              : Colors.transparent,
          borderRadius: AcademyDesignMetrics.borderRadius(context),
          border: Border.all(
              color: active ? scheme.primary : scheme.outline,
              width: active ? 1.4 : 1)),
      child: Row(children: [
        Icon(icon, size: 18, color: scheme.primary),
        const SizedBox(width: 8),
        Expanded(
            child: Text(label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: Theme.of(context)
                    .textTheme
                    .labelLarge
                    ?.copyWith(color: color))),
        Icon(Icons.keyboard_arrow_down_rounded, color: scheme.primary),
      ]),
    );
  }
}

/// A button that shows or hides extra filters, with the number of hidden
/// filters in use (V6.207 phase 7).
class HorizonMoreFiltersButton extends StatelessWidget {
  const HorizonMoreFiltersButton(
      {super.key,
      required this.expanded,
      required this.activeCount,
      required this.onPressed});

  final bool expanded;
  final int activeCount;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return Align(
      alignment: AlignmentDirectional.centerStart,
      child: TextButton.icon(
          onPressed: onPressed,
          icon: Icon(expanded ? Icons.expand_less_rounded : Icons.tune_rounded),
          label: Text(expanded
              ? 'خيارات أقل'
              : activeCount == 0
                  ? 'خيارات تصفية أكثر'
                  : 'خيارات تصفية أكثر ($activeCount مفعّلة)')),
    );
  }
}
