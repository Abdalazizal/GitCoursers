import 'package:flutter/material.dart';
import '../../../app/institution_visual_theme.dart';

/// Apply institution settings only in snow mode; preserve prior local sizes.
class KnowledgeEditorDesign {
  static double space(BuildContext context, double base) {
    final visual = Theme.of(context).extension<InstitutionVisualTheme>();
    if (visual == null || visual.mode != 'snow') return base;
    return base *
        (visual.options.spacing == 'compact'
            ? 0.8
            : visual.options.spacing == 'relaxed'
                ? 1.3
                : 1.0);
  }

  static EdgeInsets padding(BuildContext context, double base) =>
      EdgeInsets.all(space(context, base));
  static BorderRadius radius(BuildContext context, double base) {
    final visual = Theme.of(context).extension<InstitutionVisualTheme>();
    return BorderRadius.circular(visual != null && visual.mode != 'legacy'
        ? (visual.mode == 'snow'
            ? visual.options.radiusFor(visual.radius)
            : visual.radius)
        : base);
  }
}
