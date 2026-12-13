import '../../../app/appearance.dart';
import '../../../app/widgets/academy_design_metrics.dart';
import 'package:flutter/material.dart';

import '../../../app/horizon_theme_extension.dart';
import '../../../app/institution_visual_theme.dart';
import '../../../app/institution_visual_options.dart';
import '../../../app/institution_snow_components.dart';

/// Visual tokens for the Programs experience, based on the approved student
/// panel reference. These are scoped to Programs; they do not mutate the
/// academy-wide Appearance Studio settings or other screens.
@immutable
abstract final class AcademyProgramVisualIdentity {
  static const deepNavy = Color(0xFF063575);
  static const midnight = Color(0xFF06234E);
  static const royalBlue = Color(0xFF0866C7);
  static const brightCyan = Color(0xFF12D8F2);
  static const ice = Color(0xFFF0F7FF);
  static const mist = Color(0xFFE4F0FF);
  static const whiteGlass = Color(0xFFF9FCFF);
  static const stroke = Color(0xFFC6DBF5);
  static const muted = Color(0xFF577293);
  static const green = Color(0xFF079B70);
  static const amber = Color(0xFFB77516);
  static const red = Color(0xFFC14B50);

  static const background = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [Color(0xFFF7FAFF), ice, Color(0xFFE1EFFF)],
    stops: [0, .52, 1],
  );

  static Color token(BuildContext context, Color legacy) {
    final theme = Theme.of(context);
    final prefs = theme.extension<InstitutionVisualTheme>();
    // The fixed light tokens were drawn for light pages; in the dark theme
    // they follow the color scheme too (otherwise a light page shows up
    // with dark-theme text on it).
    if (prefs?.mode == 'application' ||
        (theme.brightness == Brightness.dark && prefs?.mode != 'snow')) {
      final colors = theme.colorScheme;
      if (legacy == deepNavy || legacy == royalBlue) return colors.primary;
      if (legacy == midnight) return colors.onSurface;
      if (legacy == stroke) return colors.outlineVariant;
      if (legacy == mist) return colors.surfaceContainerHigh;
      if (legacy == ice) return theme.scaffoldBackgroundColor;
      if (legacy == whiteGlass) return colors.surface;
      if (legacy == muted) return colors.onSurfaceVariant;
      return legacy;
    }
    if (prefs?.mode != 'snow') return legacy;
    final o = prefs!.options;
    if (legacy == deepNavy) return o.primary;
    if (legacy == royalBlue) return o.secondary;
    if (legacy == midnight) return o.ink;
    if (legacy == stroke) return o.stroke;
    if (legacy == mist) return o.gradientEnd;
    if (legacy == ice) return o.background;
    if (legacy == whiteGlass) return Colors.white;
    if (legacy == muted) return Color.lerp(o.ink, Colors.white, .22)!;
    return legacy;
  }

  /// The background of a white card whose text uses [token] colors: white
  /// where the tokens keep their light values, the scheme's surface where
  /// they follow the theme (dark mode, application mode), so the light text
  /// of the dark theme is never drawn on a white card.
  static Color cardFor(BuildContext context) {
    final mapped = token(context, whiteGlass);
    return mapped == whiteGlass ? Colors.white : mapped;
  }

  static LinearGradient backgroundFor(ThemeData parent) {
    final prefs = parent.extension<InstitutionVisualTheme>();
    if (prefs?.mode == 'application') {
      return LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [parent.scaffoldBackgroundColor, parent.colorScheme.surface]);
    }
    if (prefs?.mode != 'snow') return background;
    final o = prefs!.options;
    return LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          o.palette == 'ice'
              ? const Color(0xFFF9FCFF)
              : Color.lerp(Colors.white, o.background, .35)!,
          o.background,
          o.gradientEnd
        ],
        stops: const [
          0,
          .52,
          1
        ]);
  }

  /// The banner gradient behind white titles and text. Colors taken from
  /// the theme (which are lightened in dark mode so they read on a dark
  /// page) are darkened here until white text on every stop reaches 6:1,
  /// so the lightest corner still passes WCAG AA (4.5:1).
  static LinearGradient navigationFor(ThemeData parent) {
    final prefs = parent.extension<InstitutionVisualTheme>();
    Color underWhite(Color c) =>
        Appearance.ensureContrast(c, Colors.white, min: 6);
    if (prefs?.mode == 'application') {
      return LinearGradient(
          begin: Alignment.topRight,
          end: Alignment.bottomLeft,
          colors: [
            underWhite(
                Color.lerp(Colors.black, parent.colorScheme.primary, .50)!),
            underWhite(
                Color.lerp(Colors.black, parent.colorScheme.primary, .62)!)
          ]);
    }
    if (prefs?.mode != 'snow') return navGradient;
    final o = prefs!.options;
    return LinearGradient(
        begin: Alignment.topRight,
        end: Alignment.bottomLeft,
        colors: [
          underWhite(Color.lerp(Colors.black, o.primary, .82)!),
          underWhite(o.primary),
          underWhite(o.secondary)
        ]);
  }

  static const navGradient = LinearGradient(
    begin: Alignment.topRight,
    end: Alignment.bottomLeft,
    colors: [midnight, deepNavy, Color(0xFF075D9D)],
  );

  static const hero = HorizonThemeExtension(
    heroStart: deepNavy,
    heroEnd: Color(0xFF0768BD),
    accent: brightCyan,
    cardBorder: stroke,
  );

  /// Isolate this identity to the programs interface; avoid global settings
  /// changes and keep inherited typography, localization and accessibility.
  static ThemeData theme(ThemeData parent) {
    final prefs = parent.extension<InstitutionVisualTheme>();
    if (prefs?.mode == 'application') return parent;
    final snow = prefs?.mode == 'snow';
    final options = snow ? prefs!.options : const InstitutionVisualOptions();
    final radius = snow ? options.radiusFor(prefs!.radius) : 20.0;
    final primary = snow ? options.primary : deepNavy;
    final secondary = snow ? options.secondary : royalBlue;
    final ink = snow ? options.ink : midnight;
    final base = snow
        ? ColorScheme.fromSeed(seedColor: primary, brightness: Brightness.light)
        : parent.colorScheme;
    final colors = base.copyWith(
      brightness: Brightness.light,
      primary: primary,
      onPrimary: Colors.white,
      primaryContainer: snow ? options.gradientEnd : mist,
      onPrimaryContainer: ink,
      secondary: secondary,
      onSecondary: Colors.white,
      secondaryContainer: snow ? options.gradientEnd : const Color(0xFFD9F6FF),
      onSecondaryContainer: ink,
      tertiary: green,
      onTertiary: Colors.white,
      surface: snow ? Colors.white : whiteGlass,
      onSurface: ink,
      onSurfaceVariant: snow ? Color.lerp(ink, Colors.white, .22)! : muted,
      surfaceContainerHighest:
          snow ? options.gradientEnd : const Color(0xFFD8E7F8),
      outline: snow ? options.stroke : stroke,
      error: red,
    );
    final resolved = parent.copyWith(
      brightness: Brightness.light,
      colorScheme: colors,
      // A dark global preset must never leave white text on ice-blue cards.
      // TextTheme.apply keeps the institution's font family and type scale.
      textTheme: parent.textTheme.apply(bodyColor: ink, displayColor: ink),
      iconTheme: parent.iconTheme.copyWith(color: primary),
      dividerColor: snow ? options.stroke : stroke,
      scaffoldBackgroundColor: snow ? options.background : ice,
      canvasColor: snow ? options.background : ice,
      appBarTheme: parent.appBarTheme.copyWith(
        backgroundColor: primary,
        foregroundColor: Colors.white,
        surfaceTintColor: Colors.transparent,
        elevation: 0,
        centerTitle: false,
        titleTextStyle: parent.textTheme.titleLarge
            ?.copyWith(color: Colors.white, fontWeight: FontWeight.w800),
      ),
      cardTheme: CardThemeData(
        color: snow ? Colors.white : whiteGlass,
        surfaceTintColor: Colors.transparent,
        elevation: snow ? 0 : 1.1,
        margin: snow ? EdgeInsets.symmetric(vertical: options.cardGap) : null,
        shadowColor: deepNavy.withValues(alpha: .10),
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(radius),
          side: BorderSide(color: snow ? options.stroke : stroke, width: .8),
        ),
      ),
      inputDecorationTheme: InputDecorationTheme(
        filled: true,
        fillColor: Colors.white,
        contentPadding: EdgeInsets.symmetric(
            horizontal: 15, vertical: snow ? options.verticalPadding : 14),
        enabledBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(snow ? radius : 16),
          borderSide: BorderSide(color: snow ? options.stroke : stroke),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: BorderRadius.circular(snow ? radius : 16),
          borderSide: BorderSide(color: secondary, width: 1.8),
        ),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          backgroundColor: secondary,
          foregroundColor: Colors.white,
          minimumSize: Size(0, snow ? 48 : 46),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(snow ? radius : 15)),
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          foregroundColor: primary,
          side: BorderSide(color: secondary),
          minimumSize: Size(0, snow ? 48 : 44),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(snow ? radius : 15)),
        ),
      ),
      chipTheme: ChipThemeData(
        backgroundColor: snow ? options.background : const Color(0xFFE9F5FF),
        selectedColor: snow ? options.gradientEnd : const Color(0xFFD3F8FF),
        shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(snow ? radius : 13),
            side: BorderSide(color: snow ? options.stroke : stroke)),
        side: BorderSide(color: snow ? options.stroke : stroke),
      ),
      listTileTheme: snow
          ? parent.listTileTheme.copyWith(
              contentPadding: EdgeInsets.symmetric(
                  horizontal: 16, vertical: options.tilePadding))
          : parent.listTileTheme,
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: secondary,
        linearTrackColor: snow ? options.gradientEnd : const Color(0xFFD6E6F7),
      ),
      extensions: [
        ...parent.extensions.values
            .where((extension) => extension is! HorizonThemeExtension),
        snow
            ? HorizonThemeExtension(
                heroStart: primary,
                heroEnd: secondary,
                accent: secondary,
                cardBorder: options.stroke)
            : hero,
      ],
    );
    return snow
        ? InstitutionSnowComponents.apply(resolved, options, radius)
        : resolved;
  }

  static Color metricTint(Color color) => Color.lerp(Colors.white, color, .09)!;
}

/// Muted-glass information tile with the same accessible high-contrast ink.
/// Simple linear gradients are cheap to rasterize even in smooth mode.
class AcademyProgramMetricTile extends StatelessWidget {
  const AcademyProgramMetricTile(
      {super.key,
      required this.label,
      required this.value,
      required this.icon,
      required this.accent});

  final String label;
  final String value;
  final IconData icon;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    final prefs = Theme.of(context).extension<InstitutionVisualTheme>();
    final snow = prefs?.mode == 'snow';
    final o = snow ? prefs!.options : const InstitutionVisualOptions();
    final radius = snow ? o.radiusFor(prefs!.radius) : 19.0;
    return Semantics(
        label: '$label: $value',
        child: DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(radius),
            gradient: LinearGradient(
              begin: Alignment.topRight,
              end: Alignment.bottomLeft,
              colors: [
                AcademyProgramVisualIdentity.metricTint(accent),
                Colors.white
              ],
            ),
            border: Border.all(
                color: snow ? o.stroke : AcademyProgramVisualIdentity.stroke),
          ),
          child: Padding(
              padding: EdgeInsets.symmetric(
                  horizontal: 13, vertical: snow ? o.verticalPadding : 13),
              child: Row(children: [
                Container(
                  padding: const EdgeInsets.all(9),
                  decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: .80),
                      borderRadius: AcademyDesignMetrics.scaled(context, 13)),
                  child: Icon(icon, size: 22, color: accent),
                ),
                const SizedBox(width: 9),
                Expanded(
                    child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        mainAxisSize: MainAxisSize.min,
                        children: [
                      Text(value,
                          style: Theme.of(context)
                              .textTheme
                              .titleLarge
                              ?.copyWith(
                                  color: snow
                                      ? o.ink
                                      : AcademyProgramVisualIdentity.midnight,
                                  fontWeight: FontWeight.w900)),
                      Text(label,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context)
                              .textTheme
                              .labelSmall
                              ?.copyWith(
                                  color: AcademyProgramVisualIdentity.token(
                                      context,
                                      AcademyProgramVisualIdentity.muted),
                                  fontWeight: FontWeight.w700)),
                    ])),
              ])),
        ));
  }
}
