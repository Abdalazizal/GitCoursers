import '../../app/institution_visual_theme.dart';
import 'package:flutter/material.dart';

/// Shared, scoped identity for foundation administration screens.
/// Respects RTL and remains usable on phone and web without a global theme override.
class FoundationDesign {
  static const navy = Color(0xFF0B1528);
  static const surface = Color(0xFF14233B);
  static const gold = Color(0xFFE5C17B);
  static const violet = Color(0xFF9063D8);
  static const ivory = Color(0xFFF8F5EE);
  static ThemeData theme(BuildContext context) {
    final base = Theme.of(context);
    if (base.extension<InstitutionVisualTheme>()?.mode != null &&
        base.extension<InstitutionVisualTheme>()?.mode != 'legacy') {
      return InstitutionVisualTheme.resolve(context, legacySnow: false);
    }
    return base.copyWith(
      brightness: Brightness.dark,
      textTheme: base.textTheme.apply(bodyColor: ivory, displayColor: ivory),
      scaffoldBackgroundColor: navy,
      colorScheme: const ColorScheme.dark(
          primary: gold,
          secondary: violet,
          surface: surface,
          onSurface: ivory,
          onPrimary: navy),
      appBarTheme: const AppBarTheme(
          backgroundColor: navy,
          foregroundColor: ivory,
          centerTitle: false,
          elevation: 0),
      cardTheme: const CardThemeData(
          color: surface,
          elevation: 0,
          margin: EdgeInsets.symmetric(vertical: 6)),
      inputDecorationTheme: InputDecorationTheme(
          filled: true,
          fillColor: surface,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(14)),
          contentPadding:
              const EdgeInsets.symmetric(horizontal: 14, vertical: 14)),
      filledButtonTheme: FilledButtonThemeData(
          style: FilledButton.styleFrom(
              backgroundColor: gold,
              foregroundColor: navy,
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12)))),
    );
  }
}

class FoundationMetric extends StatelessWidget {
  const FoundationMetric(
      {super.key,
      required this.title,
      required this.value,
      required this.icon,
      this.warning = false});
  final String title, value;
  final IconData icon;
  final bool warning;
  @override
  Widget build(BuildContext context) {
    final prefs = Theme.of(context).extension<InstitutionVisualTheme>();
    final padding =
        prefs?.mode == 'snow' ? prefs!.options.verticalPadding + 2 : 16.0;
    return Card(
        child: Padding(
            padding: EdgeInsets.all(padding),
            child: Row(children: [
              Icon(icon,
                  color: warning
                      ? Theme.of(context).colorScheme.error
                      : Theme.of(context).colorScheme.primary),
              const SizedBox(width: 12),
              Expanded(
                  child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                    Text(title,
                        style: TextStyle(
                            color: Theme.of(context)
                                .colorScheme
                                .onSurfaceVariant)),
                    const SizedBox(height: 4),
                    Text(value,
                        style: const TextStyle(
                            fontSize: 22, fontWeight: FontWeight.bold)),
                  ])),
            ])));
  }
}
