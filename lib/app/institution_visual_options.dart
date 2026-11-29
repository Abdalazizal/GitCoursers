import 'dart:convert';
import 'package:flutter/material.dart';

/// Local, opt-in controls for the snow identity. Defaults reproduce V6.189.
@immutable
class InstitutionVisualOptions {
  const InstitutionVisualOptions(
      {this.palette = 'ice', this.spacing = 'balanced', this.radius});
  static const storageKey = 'institution_visual_options_v1';
  static const palettes = {
    'ice': 'ثلجي أزرق',
    'jade': 'ثلجي زمردي',
    'iris': 'ثلجي بنفسجي'
  };
  static const spacings = {
    'compact': 'متقارب',
    'balanced': 'متوازن',
    'relaxed': 'واسع'
  };
  final String palette, spacing;
  final double? radius;
  bool get valid =>
      palettes.containsKey(palette) &&
      spacings.containsKey(spacing) &&
      (radius == null || (radius!.isFinite && radius! >= 8 && radius! <= 30));
  factory InstitutionVisualOptions.read(String? raw) {
    if (raw == null) return const InstitutionVisualOptions();
    try {
      final m = jsonDecode(raw);
      if (m is! Map ||
          m['version'] != 1 ||
          m['palette'] is! String ||
          m['spacing'] is! String ||
          m['radius'] != null && m['radius'] is! num) {
        return const InstitutionVisualOptions();
      }
      final v = InstitutionVisualOptions(
          palette: m['palette'] as String,
          spacing: m['spacing'] as String,
          radius: (m['radius'] as num?)?.toDouble());
      return v.valid ? v : const InstitutionVisualOptions();
    } catch (_) {
      return const InstitutionVisualOptions();
    }
  }
  String encode() {
    if (!valid) {
      throw const FormatException('invalid institution visual options');
    }
    return jsonEncode({
      'version': 1,
      'palette': palette,
      'spacing': spacing,
      'radius': radius
    });
  }

  double radiusFor(double parent) =>
      (radius ?? (parent.isFinite ? parent : 18)).clamp(8.0, 30.0).toDouble();
  double get verticalPadding => spacing == 'compact'
      ? 10
      : spacing == 'relaxed'
          ? 18
          : 14;
  double get cardGap => spacing == 'compact'
      ? 4
      : spacing == 'relaxed'
          ? 10
          : 6;
  double get tilePadding => spacing == 'compact'
      ? 2
      : spacing == 'relaxed'
          ? 10
          : 6;
  Color get primary => switch (palette) {
        'jade' => const Color(0xFF235C52),
        'iris' => const Color(0xFF554A80),
        _ => const Color(0xFF345B75)
      };
  Color get secondary => switch (palette) {
        'jade' => const Color(0xFF206A60),
        'iris' => const Color(0xFF65558E),
        _ => const Color(0xFF236781)
      };
  Color get ink => switch (palette) {
        'jade' => const Color(0xFF163C37),
        'iris' => const Color(0xFF302747),
        _ => const Color(0xFF173A56)
      };
  Color get background => switch (palette) {
        'jade' => const Color(0xFFF0F8F6),
        'iris' => const Color(0xFFF5F3FB),
        _ => const Color(0xFFF0F7FC)
      };
  Color get gradientEnd => switch (palette) {
        'jade' => const Color(0xFFDDEFEA),
        'iris' => const Color(0xFFE9E3F6),
        _ => const Color(0xFFE1EDF6)
      };
  Color get stroke => switch (palette) {
        'jade' => const Color(0xFFB8D9D1),
        'iris' => const Color(0xFFD5CDE8),
        _ => const Color(0xFFC6DBF5)
      };
}
