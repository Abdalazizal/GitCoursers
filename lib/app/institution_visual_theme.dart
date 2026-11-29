import 'package:flutter/material.dart';
import 'institution_visual_options.dart';
import 'institution_snow_components.dart';
import 'horizon_theme_extension.dart';

/// Independent visual choice for the institutional and reporting screens.
@immutable
class InstitutionVisualTheme extends ThemeExtension<InstitutionVisualTheme> {
  const InstitutionVisualTheme(this.mode, this.radius,
      {this.options = const InstitutionVisualOptions()});
  final InstitutionVisualOptions options;
  static const modes = ['legacy', 'snow', 'application'];
  final String mode;
  final double radius;
  @override
  InstitutionVisualTheme copyWith(
          {String? mode, double? radius, InstitutionVisualOptions? options}) =>
      InstitutionVisualTheme(mode ?? this.mode, radius ?? this.radius,
          options: options ?? this.options);
  @override
  InstitutionVisualTheme lerp(
          ThemeExtension<InstitutionVisualTheme>? other, double t) =>
      other is InstitutionVisualTheme
          ? InstitutionVisualTheme(
              t < .5 ? mode : other.mode, radius + (other.radius - radius) * t,
              options: t < .5 ? options : other.options)
          : this;
  static ThemeData resolve(BuildContext context, {required bool legacySnow}) {
    return resolveFrom(Theme.of(context), legacySnow: legacySnow);
  }

  static ThemeData resolveFrom(ThemeData parent, {required bool legacySnow}) {
    final prefs = parent.extension<InstitutionVisualTheme>() ??
        const InstitutionVisualTheme('application', 14);
    if (prefs.mode == 'application') return parent;
    final options =
        prefs.mode == 'snow' ? prefs.options : const InstitutionVisualOptions();
    final light = prefs.mode == 'snow' || legacySnow;
    final bg = light ? options.background : const Color(0xff0b1528),
        surface = light ? Colors.white : const Color(0xff14233b),
        ink = light ? options.ink : const Color(0xfff8f5ee),
        primary = light ? options.primary : const Color(0xffe5c17b);
    final brightness = light ? Brightness.light : Brightness.dark;
    final scheme =
        ColorScheme.fromSeed(seedColor: primary, brightness: brightness)
            .copyWith(
                primary: primary,
                onPrimary: light ? Colors.white : bg,
                surface: surface,
                onSurface: ink,
                secondary: light ? options.secondary : const Color(0xff9063d8),
                onSecondary: light ? Colors.white : bg);
    final radius = options.radiusFor(prefs.radius);
    final resolved = ThemeData(
        useMaterial3: true,
        brightness: brightness,
        colorScheme: scheme,
        scaffoldBackgroundColor: bg,
        fontFamily: parent.textTheme.bodyMedium?.fontFamily,
        textTheme: parent.textTheme.apply(bodyColor: ink, displayColor: ink),
        appBarTheme: AppBarTheme(
            backgroundColor: bg, foregroundColor: ink, elevation: 0),
        cardTheme: CardThemeData(
            color: surface,
            elevation: 0,
            margin: EdgeInsets.symmetric(vertical: options.cardGap),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius),
                side: BorderSide(color: scheme.outlineVariant))),
        inputDecorationTheme: InputDecorationTheme(
            filled: true,
            fillColor: surface,
            border:
                OutlineInputBorder(borderRadius: BorderRadius.circular(radius)),
            contentPadding: EdgeInsets.symmetric(
                horizontal: 14, vertical: options.verticalPadding)),
        filledButtonTheme: FilledButtonThemeData(
            style: FilledButton.styleFrom(
                backgroundColor: primary,
                foregroundColor: scheme.onPrimary,
                minimumSize: const Size(48, 48),
                padding: EdgeInsets.symmetric(
                    horizontal: 20, vertical: options.verticalPadding),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(radius)))),
        listTileTheme: ListTileThemeData(
            iconColor: scheme.primary,
            textColor: ink,
            contentPadding: EdgeInsets.symmetric(
                horizontal: 16, vertical: options.tilePadding),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius))),
        outlinedButtonTheme: OutlinedButtonThemeData(
            style: OutlinedButton.styleFrom(
                foregroundColor: primary,
                side: BorderSide(color: scheme.outline),
                minimumSize: const Size(48, 48),
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(radius)))),
        chipTheme: ChipThemeData(
            backgroundColor: scheme.surfaceContainerLow,
            selectedColor: scheme.secondaryContainer,
            side: BorderSide(color: scheme.outlineVariant),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(radius))),
        dividerTheme: DividerThemeData(color: scheme.outlineVariant, space: 20),
        tabBarTheme: TabBarThemeData(
            labelColor: primary,
            unselectedLabelColor: scheme.onSurfaceVariant,
            indicatorColor: primary,
            dividerColor: scheme.outlineVariant),
        pageTransitionsTheme: parent.pageTransitionsTheme,
        extensions: prefs.mode == 'snow'
            ? [
                ...parent.extensions.values
                    .where((e) => e is! HorizonThemeExtension),
                HorizonThemeExtension(
                    heroStart: options.primary,
                    heroEnd: options.secondary,
                    accent: options.secondary,
                    cardBorder: options.stroke)
              ]
            : parent.extensions.values);
    return prefs.mode == 'snow'
        ? InstitutionSnowComponents.apply(resolved, options, radius)
        : resolved;
  }
}
