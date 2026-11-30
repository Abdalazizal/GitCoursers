import 'package:flutter/material.dart';

/// Shape of every button, chip and segmented control in the app.
enum ButtonShape { rounded, pill, square }

/// Height and padding of buttons and fields.
enum ControlSize { compact, standard, large }

/// How cards and panels are drawn.
enum CardStyle { soft, outlined, flat }

/// Spacing inside lists, fields and controls.
enum UiDensity { compact, standard, comfortable }

/// The typeface of every screen.
enum Typeface { plex, system }

/// How icon badges (the small icon squares in rows and headers) are drawn.
enum BadgeStyle { tinted, outlined, solid }

/// Component-level design settings (V6.207 phase 6): one choice changes
/// every button, card, list row, chip, field and icon badge on every screen,
/// because the theme and the shared components read it. Stored with the
/// rest of the appearance on the device.
@immutable
class ComponentStyle {
  const ComponentStyle(
      {this.buttonShape = ButtonShape.rounded,
      this.controlSize = ControlSize.standard,
      this.cardStyle = CardStyle.soft,
      this.density = UiDensity.standard,
      this.typeface = Typeface.plex,
      this.badgeStyle = BadgeStyle.tinted});

  final ButtonShape buttonShape;
  final ControlSize controlSize;
  final CardStyle cardStyle;
  final UiDensity density;
  final Typeface typeface;
  final BadgeStyle badgeStyle;

  static const defaults = ComponentStyle();

  /// Arabic names shown in the component studio.
  static const labels = <Object, String>{
    ButtonShape.rounded: 'مستدير',
    ButtonShape.pill: 'كبسولة',
    ButtonShape.square: 'حاد',
    ControlSize.compact: 'مضغوط',
    ControlSize.standard: 'قياسي',
    ControlSize.large: 'كبير',
    CardStyle.soft: 'ناعمة بعمق',
    CardStyle.outlined: 'بإطار',
    CardStyle.flat: 'مسطحة',
    UiDensity.compact: 'متقارب',
    UiDensity.standard: 'متوازن',
    UiDensity.comfortable: 'مريح',
    Typeface.plex: 'خط الأكاديمية',
    Typeface.system: 'خط الجهاز',
    BadgeStyle.tinted: 'ملوّنة خفيفة',
    BadgeStyle.outlined: 'بإطار',
    BadgeStyle.solid: 'مصمتة',
  };

  Map<String, String> toJson() => {
        'buttonShape': buttonShape.name,
        'controlSize': controlSize.name,
        'cardStyle': cardStyle.name,
        'density': density.name,
        'typeface': typeface.name,
        'badgeStyle': badgeStyle.name,
      };

  /// Reads stored settings; anything missing or unknown keeps its default,
  /// so an old or damaged record never breaks the theme.
  static ComponentStyle fromJson(Object? raw) {
    if (raw is! Map) return defaults;
    T pick<T extends Enum>(List<T> values, Object? name, T fallback) {
      for (final v in values) {
        if (v.name == name) return v;
      }
      return fallback;
    }

    return ComponentStyle(
        buttonShape:
            pick(ButtonShape.values, raw['buttonShape'], defaults.buttonShape),
        controlSize:
            pick(ControlSize.values, raw['controlSize'], defaults.controlSize),
        cardStyle: pick(CardStyle.values, raw['cardStyle'], defaults.cardStyle),
        density: pick(UiDensity.values, raw['density'], defaults.density),
        typeface: pick(Typeface.values, raw['typeface'], defaults.typeface),
        badgeStyle:
            pick(BadgeStyle.values, raw['badgeStyle'], defaults.badgeStyle));
  }

  ComponentStyle copyWith(
          {ButtonShape? buttonShape,
          ControlSize? controlSize,
          CardStyle? cardStyle,
          UiDensity? density,
          Typeface? typeface,
          BadgeStyle? badgeStyle}) =>
      ComponentStyle(
          buttonShape: buttonShape ?? this.buttonShape,
          controlSize: controlSize ?? this.controlSize,
          cardStyle: cardStyle ?? this.cardStyle,
          density: density ?? this.density,
          typeface: typeface ?? this.typeface,
          badgeStyle: badgeStyle ?? this.badgeStyle);

  /// The border of buttons and chips at the user's corner setting [radius].
  OutlinedBorder buttonBorder(double radius) => switch (buttonShape) {
        ButtonShape.pill => const StadiumBorder(),
        ButtonShape.square => RoundedRectangleBorder(
            borderRadius: BorderRadius.circular((radius / 3).clamp(3, 8))),
        ButtonShape.rounded =>
          RoundedRectangleBorder(borderRadius: BorderRadius.circular(radius)),
      };

  /// Minimum height of buttons. Tap targets stay at least 48 (padded).
  double get controlHeight => switch (controlSize) {
        ControlSize.compact => 40,
        ControlSize.standard => 48,
        ControlSize.large => 56,
      };

  EdgeInsets get buttonPadding => switch (controlSize) {
        ControlSize.compact =>
          const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
        ControlSize.standard =>
          const EdgeInsets.symmetric(horizontal: 20, vertical: 14),
        ControlSize.large =>
          const EdgeInsets.symmetric(horizontal: 26, vertical: 17),
      };

  VisualDensity get visualDensity => switch (density) {
        UiDensity.compact => const VisualDensity(horizontal: -2, vertical: -2),
        UiDensity.standard => VisualDensity.standard,
        UiDensity.comfortable =>
          const VisualDensity(horizontal: 1, vertical: 1),
      };

  /// Vertical padding inside list rows.
  double get listVerticalPadding => switch (density) {
        UiDensity.compact => 6,
        UiDensity.standard => 10,
        UiDensity.comfortable => 14,
      };

  /// Vertical padding inside text fields.
  double get fieldVerticalPadding => switch (density) {
        UiDensity.compact => 12,
        UiDensity.standard => 17,
        UiDensity.comfortable => 21,
      };

  @override
  bool operator ==(Object other) =>
      other is ComponentStyle &&
      other.buttonShape == buttonShape &&
      other.controlSize == controlSize &&
      other.cardStyle == cardStyle &&
      other.density == density &&
      other.typeface == typeface &&
      other.badgeStyle == badgeStyle;

  @override
  int get hashCode => Object.hash(
      buttonShape, controlSize, cardStyle, density, typeface, badgeStyle);
}
