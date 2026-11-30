import 'package:flutter/material.dart';

import 'component_style.dart';

/// Shared visual tokens that go beyond ColorScheme: hero gradient endpoints,
/// the accent used for highlights, and a soft card border. Stored on ThemeData
/// so every screen reads the same palette and re-themes together.
@immutable
class HorizonThemeExtension extends ThemeExtension<HorizonThemeExtension> {
  const HorizonThemeExtension({
    required this.heroStart,
    required this.heroEnd,
    required this.accent,
    required this.cardBorder,
    this.badgeStyle = BadgeStyle.tinted,
  });

  final Color heroStart;
  final Color heroEnd;
  final Color accent;
  final Color cardBorder;

  /// How icon badges are drawn (component studio, V6.207 phase 6).
  final BadgeStyle badgeStyle;

  /// Safe fallback used when a theme was built without this extension.
  static const fallback = HorizonThemeExtension(
    heroStart: Color(0xFF1E1B4B),
    heroEnd: Color(0xFF6D28D9),
    accent: Color(0xFF22D3EE),
    cardBorder: Color(0x1F0F172A),
  );

  static HorizonThemeExtension of(BuildContext context) =>
      Theme.of(context).extension<HorizonThemeExtension>() ?? fallback;

  @override
  HorizonThemeExtension copyWith(
          {Color? heroStart,
          Color? heroEnd,
          Color? accent,
          Color? cardBorder,
          BadgeStyle? badgeStyle}) =>
      HorizonThemeExtension(
        heroStart: heroStart ?? this.heroStart,
        heroEnd: heroEnd ?? this.heroEnd,
        accent: accent ?? this.accent,
        cardBorder: cardBorder ?? this.cardBorder,
        badgeStyle: badgeStyle ?? this.badgeStyle,
      );

  @override
  HorizonThemeExtension lerp(
      ThemeExtension<HorizonThemeExtension>? other, double t) {
    if (other is! HorizonThemeExtension) return this;
    return HorizonThemeExtension(
      heroStart: Color.lerp(heroStart, other.heroStart, t)!,
      heroEnd: Color.lerp(heroEnd, other.heroEnd, t)!,
      accent: Color.lerp(accent, other.accent, t)!,
      cardBorder: Color.lerp(cardBorder, other.cardBorder, t)!,
      badgeStyle: t < .5 ? badgeStyle : other.badgeStyle,
    );
  }
}
