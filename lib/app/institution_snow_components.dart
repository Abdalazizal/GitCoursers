import 'package:flutter/material.dart';
import 'institution_visual_options.dart';

/// Controls shared by both institutional and academic snow scopes. Other
/// appearance modes retain the previous component themes.
abstract final class InstitutionSnowComponents {
  static ThemeData apply(
      ThemeData base, InstitutionVisualOptions options, double radius) {
    final shape = RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(radius),
        side: BorderSide(color: options.stroke));
    final primary = options.primary,
        ink = options.ink,
        scheme = base.colorScheme;
    final inputRadius = BorderRadius.circular(radius);
    OutlineInputBorder fieldBorder(Color color, {double width = 1}) =>
        OutlineInputBorder(
            borderRadius: inputRadius,
            borderSide: BorderSide(color: color, width: width));
    return base.copyWith(
      inputDecorationTheme: base.inputDecorationTheme.copyWith(
          filled: true,
          fillColor: Colors.white,
          border: fieldBorder(options.stroke),
          enabledBorder: fieldBorder(options.stroke),
          focusedBorder: fieldBorder(primary, width: 2),
          errorBorder: fieldBorder(scheme.error),
          focusedErrorBorder: fieldBorder(scheme.error, width: 2),
          disabledBorder: fieldBorder(options.stroke),
          labelStyle: TextStyle(color: ink),
          hintStyle: TextStyle(color: scheme.onSurfaceVariant)),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
          backgroundColor: primary,
          foregroundColor: Colors.white,
          shape: RoundedRectangleBorder(borderRadius: inputRadius),
          elevation: 2),
      bottomNavigationBarTheme: BottomNavigationBarThemeData(
          backgroundColor: Colors.white,
          selectedItemColor: primary,
          unselectedItemColor: scheme.onSurfaceVariant,
          type: BottomNavigationBarType.fixed),
      navigationRailTheme: NavigationRailThemeData(
          backgroundColor: Colors.white,
          indicatorColor: options.gradientEnd,
          indicatorShape: RoundedRectangleBorder(borderRadius: inputRadius),
          selectedIconTheme: IconThemeData(color: primary),
          unselectedIconTheme: IconThemeData(color: scheme.onSurfaceVariant),
          selectedLabelTextStyle: TextStyle(color: ink),
          unselectedLabelTextStyle: TextStyle(color: scheme.onSurfaceVariant)),
      badgeTheme:
          BadgeThemeData(backgroundColor: primary, textColor: Colors.white),
      bannerTheme: MaterialBannerThemeData(
          backgroundColor: options.gradientEnd,
          contentTextStyle: base.textTheme.bodyMedium?.copyWith(color: ink)),
      iconTheme: IconThemeData(color: primary),
      dividerTheme: DividerThemeData(
          color: options.stroke, space: options.verticalPadding),
      listTileTheme: ListTileThemeData(
          iconColor: primary,
          textColor: ink,
          selectedColor: primary,
          selectedTileColor: options.gradientEnd,
          contentPadding: EdgeInsets.symmetric(
              horizontal: 16, vertical: options.tilePadding),
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius))),
      dataTableTheme: DataTableThemeData(
          headingRowColor: WidgetStatePropertyAll(options.gradientEnd),
          headingTextStyle: base.textTheme.labelLarge
              ?.copyWith(color: ink, fontWeight: FontWeight.bold),
          dataTextStyle: base.textTheme.bodyMedium?.copyWith(color: ink),
          dividerThickness: 1,
          horizontalMargin: options.verticalPadding,
          columnSpacing: options.verticalPadding + 8),
      segmentedButtonTheme: SegmentedButtonThemeData(
          style: ButtonStyle(
              foregroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.disabled)
                      ? null
                      : states.contains(WidgetState.selected)
                          ? Colors.white
                          : primary),
              backgroundColor: WidgetStateProperty.resolveWith(
                  (states) => states.contains(WidgetState.disabled)
                      ? null
                      : states.contains(WidgetState.selected)
                          ? primary
                          : Colors.white),
              side: WidgetStatePropertyAll(BorderSide(color: options.stroke)),
              shape: WidgetStatePropertyAll(RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radius))))),
      tooltipTheme: TooltipThemeData(
          decoration:
              BoxDecoration(color: ink, borderRadius: BorderRadius.circular(8)),
          textStyle: base.textTheme.bodySmall?.copyWith(color: Colors.white)),
      progressIndicatorTheme: ProgressIndicatorThemeData(
          color: primary,
          linearTrackColor: options.gradientEnd,
          circularTrackColor: options.gradientEnd),
      textSelectionTheme: TextSelectionThemeData(
          cursorColor: primary,
          selectionColor: options.gradientEnd,
          selectionHandleColor: primary),
      checkboxTheme: CheckboxThemeData(
          fillColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? null
                  : states.contains(WidgetState.selected)
                      ? primary
                      : null),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(4))),
      radioTheme: RadioThemeData(
          fillColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? null
                  : states.contains(WidgetState.selected)
                      ? primary
                      : null)),
      switchTheme: SwitchThemeData(
          thumbColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? null
                  : states.contains(WidgetState.selected)
                      ? Colors.white
                      : null),
          trackColor: WidgetStateProperty.resolveWith(
              (states) => states.contains(WidgetState.disabled)
                  ? null
                  : states.contains(WidgetState.selected)
                      ? primary
                      : null)),
      sliderTheme: SliderThemeData(
          activeTrackColor: primary,
          inactiveTrackColor: options.gradientEnd,
          thumbColor: primary,
          valueIndicatorColor: primary),
      dialogTheme: DialogThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: shape,
          titleTextStyle: base.textTheme.titleLarge?.copyWith(color: ink),
          contentTextStyle: base.textTheme.bodyMedium?.copyWith(color: ink)),
      popupMenuTheme: PopupMenuThemeData(
          color: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: shape,
          textStyle: base.textTheme.bodyMedium?.copyWith(color: ink)),
      bottomSheetTheme: BottomSheetThemeData(
          backgroundColor: Colors.white,
          surfaceTintColor: Colors.transparent,
          shape: RoundedRectangleBorder(
              borderRadius:
                  BorderRadius.vertical(top: Radius.circular(radius)))),
      textButtonTheme: TextButtonThemeData(
          style: TextButton.styleFrom(
              foregroundColor: primary,
              minimumSize: const Size(48, 48),
              shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(radius)))),
      navigationBarTheme: NavigationBarThemeData(
          backgroundColor: Colors.white,
          indicatorColor: options.gradientEnd,
          indicatorShape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius)),
          iconTheme: WidgetStateProperty.resolveWith((states) => IconThemeData(
              color: states.contains(WidgetState.selected)
                  ? primary
                  : scheme.onSurfaceVariant)),
          labelTextStyle: WidgetStatePropertyAll(
              base.textTheme.labelMedium?.copyWith(color: ink))),
      datePickerTheme: DatePickerThemeData(
          backgroundColor: Colors.white,
          headerBackgroundColor: primary,
          headerForegroundColor: Colors.white,
          shape: shape),
      timePickerTheme: TimePickerThemeData(
          backgroundColor: Colors.white,
          hourMinuteColor: options.gradientEnd,
          dayPeriodColor: options.gradientEnd,
          shape: shape),
      snackBarTheme: SnackBarThemeData(
          backgroundColor: ink,
          contentTextStyle:
              base.textTheme.bodyMedium?.copyWith(color: Colors.white),
          actionTextColor: options.gradientEnd,
          behavior: SnackBarBehavior.floating,
          shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(radius))),
      expansionTileTheme: ExpansionTileThemeData(
          iconColor: primary,
          collapsedIconColor: scheme.onSurfaceVariant,
          textColor: ink,
          collapsedTextColor: ink,
          backgroundColor: Colors.white,
          collapsedBackgroundColor: Colors.white,
          shape: shape,
          collapsedShape: shape),
    );
  }
}
