import 'package:flutter/material.dart';
import 'institution_visual_theme.dart';

/// Scope-aware shared component sizing. The global application theme still
/// carries the preference extension; only actual snow scopes use these tokens.
class InstitutionSurfaceMetrics {
  const InstitutionSurfaceMetrics._(
      this.radius, this.padding, this.gap, this.snow);
  final double radius, padding, gap;
  final bool snow;
  factory InstitutionSurfaceMetrics.of(BuildContext context,
      {double legacyRadius = 18,
      double legacyPadding = 12,
      double legacyGap = 10}) {
    final theme = Theme.of(context),
        prefs = theme.extension<InstitutionVisualTheme>();
    final snow = prefs?.mode == 'snow' &&
        theme.colorScheme.primary == prefs!.options.primary &&
        theme.brightness == Brightness.light;
    if (prefs?.mode == 'application') {
      return InstitutionSurfaceMetrics._(
          prefs!.radius, legacyPadding, legacyGap, false);
    }
    if (!snow) {
      return InstitutionSurfaceMetrics._(
          legacyRadius, legacyPadding, legacyGap, false);
    }
    final profile = prefs;
    final o = profile.options;
    return InstitutionSurfaceMetrics._(
        o.radiusFor(profile.radius), o.verticalPadding, o.cardGap + 4, true);
  }
  double get iconRadius => (radius * .65).clamp(4.0, 20.0).toDouble();
}
