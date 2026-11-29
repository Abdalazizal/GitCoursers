import '../../app/institution_visual_theme.dart';
import 'package:flutter/material.dart';

/// A scoped light theme for the reporting suite. Does not change the application's
/// saved global theme or other administration screens.
class FoundationReportDesign {
  static const snow = Color(0xfff0f7fc),
      ink = Color(0xff173a56),
      accent = Color(0xff345b75);
  static ThemeData theme(BuildContext context) {
    final base = Theme.of(context);
    if (base.extension<InstitutionVisualTheme>()?.mode != null &&
        base.extension<InstitutionVisualTheme>()?.mode != 'legacy') {
      return InstitutionVisualTheme.resolve(context, legacySnow: true);
    }
    return base.copyWith(
      brightness: Brightness.light,
      textTheme: base.textTheme.apply(bodyColor: ink, displayColor: ink),
      colorScheme:
          ColorScheme.fromSeed(seedColor: accent, brightness: Brightness.light),
      scaffoldBackgroundColor: snow,
      cardTheme: const CardThemeData(
          color: Colors.white,
          elevation: 0,
          margin: EdgeInsets.symmetric(vertical: 6)),
      appBarTheme: const AppBarTheme(
          backgroundColor: snow, foregroundColor: ink, elevation: 0),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: Colors.white,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(12))),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: accent, foregroundColor: Colors.white)),
    );
  }
}
