import 'package:flutter/material.dart';

/// Stable visual scale for shared components. Values are independent of a
/// particular section's chosen palette, so re-theming remains predictable.
abstract final class DesignTokens {
  static const double space2 = 8;
  static const double space3 = 12;
  static const double space4 = 16;
  static const double space5 = 20;
  static const double space6 = 24;
  static const double radiusSmall = 10;
  static const double radiusCard = 18;
  static const double radiusPanel = 24;
  static const double contentMaxWidth = 1280;
  static const double phoneBreakpoint = 600;
  static const double tabletBreakpoint = 1000;
  static const Duration standardMotion = Duration(milliseconds: 220);

  static bool animate(BuildContext context, {required bool preference}) =>
      preference && !MediaQuery.disableAnimationsOf(context);

  /// A transparent semantic pair for section-specific primary colors.
  static Color inkOn(Color background) => background.computeLuminance() > .40
      ? const Color(0xFF111827)
      : Colors.white;
}
