import 'package:flutter/material.dart';

/// Shared shape scale for cards, fields, menus and action toolbars.
/// Reads the active Appearance ThemeData, including restored named presets.
class AcademyDesignMetrics {
  AcademyDesignMetrics._();

  static BorderRadius borderRadius(BuildContext context,
      {double fallback = 18}) {
    final shape = Theme.of(context).cardTheme.shape;
    if (shape is RoundedRectangleBorder) {
      return shape.borderRadius.resolve(Directionality.of(context));
    }
    return BorderRadius.circular(fallback);
  }

  /// The corner setting the user chose in the appearance centre (18 by
  /// default).
  static double cornerSetting(BuildContext context) =>
      borderRadius(context).topLeft.x;

  /// A corner radius designed at [designRadius] for the default setting,
  /// scaled with the user's corner setting (V6.207 unification): a chip
  /// drawn at 8 and a card at 22 keep their proportion when corners are
  /// made sharper or rounder.
  static BorderRadius scaled(BuildContext context, double designRadius) =>
      BorderRadius.circular(designRadius * cornerSetting(context) / 18);
}
