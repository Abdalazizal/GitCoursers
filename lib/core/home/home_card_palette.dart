import 'dart:math' as math;
import 'package:flutter/material.dart';

/// Single source of truth for the card color shown in the designer and dashboard.
/// A user-selected color is always visible, including for the default soft style.
class HomeCardPalette {
  static const presets = <String, String>{
    'ملكي': '7357D8',
    'ذهبي': 'C99639',
    'بحري': '167DAD',
    'زمردي': '168A72',
    'وردي': 'C65A94',
    'برتقالي': 'D87834',
    'أحمر': 'C84B56',
    'نيلي': '435DBB',
    'فيروزي': '138D95',
    'رمادي': '68778B',
    'أخضر': '548A38',
    'بنفسجي': '9257B4',
  };

  static Color? customColor(Object? raw) {
    if (raw is! String || !RegExp(r'^[0-9a-fA-F]{6}$').hasMatch(raw)) {
      return null;
    }
    return Color(int.parse('FF$raw', radix: 16));
  }

  static Color tint(Object? raw, Color fallback) =>
      customColor(raw) ?? fallback;

  /// WCAG relative luminance and contrast, shared by editor and dashboard.
  static double contrast(Color a, Color b) {
    double luminance(Color c) {
      double channel(double v) => v <= .04045
          ? v / 12.92
          : math.pow((v + .055) / 1.055, 2.4).toDouble();
      return .2126 * channel(c.r) + .7152 * channel(c.g) + .0722 * channel(c.b);
    }

    final x = luminance(a), y = luminance(b);
    return (x > y ? (x + .05) / (y + .05) : (y + .05) / (x + .05));
  }

  static String hex(Color c) {
    String byte(double v) => (v * 255)
        .round()
        .clamp(0, 255)
        .toRadixString(16)
        .padLeft(2, '0')
        .toUpperCase();
    return '${byte(c.r)}${byte(c.g)}${byte(c.b)}';
  }

  static LinearGradient? advancedGradient(
      {required Color start,
      required Color end,
      required double intensity,
      required double degrees}) {
    if (intensity <= 0) return null;
    final radians = degrees * 3.141592653589793 / 180;
    final dx = math.cos(radians), dy = math.sin(radians);
    return LinearGradient(
        begin: Alignment(-dx, -dy),
        end: Alignment(dx, dy),
        colors: [start, Color.lerp(start, end, intensity.clamp(0, 1))!]);
  }

  static Color background(
      {required Color tint,
      required bool customized,
      required String style,
      required Brightness brightness,
      required Color surface}) {
    if (style == 'tinted' || (customized && style == 'soft')) {
      return Color.alphaBlend(
          tint.withValues(alpha: brightness == Brightness.dark ? .24 : .13),
          surface);
    }
    return surface;
  }

  static LinearGradient? gradient(
      {required Color tint, required double intensity}) {
    if (intensity <= 0) return null;
    final t = intensity.clamp(0.0, 1.0);
    return LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          Color.lerp(tint, Colors.white, .35 * t)!,
          Color.lerp(tint, Colors.black, .45 * t)!
        ]);
  }

  static List<BoxShadow> shadows(
      {required Color tint, required double intensity}) {
    if (intensity <= 0) return const [];
    final t = intensity.clamp(0.0, 1.0);
    return [
      BoxShadow(
          color: tint.withValues(alpha: .32 * t),
          blurRadius: 6 + 22 * t,
          offset: Offset(0, 2 + 9 * t))
    ];
  }

  static Color border(
          {required Color tint,
          required bool customized,
          required String style}) =>
      tint.withValues(
          alpha: style == 'outlined'
              ? .85
              : customized
                  ? .52
                  : .15);
}
