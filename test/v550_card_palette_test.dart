import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_card_palette.dart';

void main() {
  test('valid HEX colors are parsed and invalid input falls back', () {
    expect(HomeCardPalette.customColor('7357D8'), const Color(0xFF7357D8));
    expect(HomeCardPalette.customColor('invalid'), isNull);
    expect(HomeCardPalette.tint(null, Colors.blue), Colors.blue);
  });

  test('soft card with a custom color changes its real background', () {
    const surface = Color(0xFF101827);
    const accent = Color(0xFF7357D8);
    final customized = HomeCardPalette.background(
        tint: accent,
        customized: true,
        style: 'soft',
        brightness: Brightness.dark,
        surface: surface);
    final normal = HomeCardPalette.background(
        tint: accent,
        customized: false,
        style: 'soft',
        brightness: Brightness.dark,
        surface: surface);
    expect(customized, isNot(normal));
    expect(normal, surface);
  });

  test('all palette choices are six digit hex values', () {
    for (final value in HomeCardPalette.presets.values) {
      expect(HomeCardPalette.customColor(value), isNotNull);
    }
  });
}
