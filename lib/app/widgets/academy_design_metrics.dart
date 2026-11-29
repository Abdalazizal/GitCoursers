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
}
