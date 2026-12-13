import 'dart:math' as math;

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

  static const Color darkInk = Color(0xFF111827);

  /// WCAG contrast ratio of two opaque colors (1 to 21).
  static double contrast(Color a, Color b) {
    final la = a.computeLuminance(), lb = b.computeLuminance();
    return (math.max(la, lb) + .05) / (math.min(la, lb) + .05);
  }

  /// Text color for a section-specific background: dark ink or white,
  /// whichever reads better on it (a fixed luminance cut chose white on
  /// mid tones, where it reached only about 3:1).
  static Color inkOn(Color background) =>
      contrast(darkInk, background) > contrast(Colors.white, background)
          ? darkInk
          : Colors.white;

  /// Gradient stops moved away from [ink] (darker under white text, lighter
  /// under dark text) until text in [ink] reaches [min] on each of them, so
  /// every corner of a banner passes WCAG AA, with room for the slight
  /// transparency or decoration drawn over it.
  static List<Color> fitUnder(Color ink, List<Color> stops, {double min = 5}) {
    final away = contrast(Colors.black, ink) >= contrast(Colors.white, ink)
        ? Colors.black
        : Colors.white;
    return [
      for (final stop in stops)
        () {
          if (contrast(ink, stop) >= min) return stop;
          for (var step = 1; step < 20; step++) {
            final moved = Color.lerp(stop, away, step / 20)!;
            if (contrast(ink, moved) >= min) return moved;
          }
          return away;
        }()
    ];
  }
}
