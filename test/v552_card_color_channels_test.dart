import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_card_palette.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test('separate color channels and effects survive normalization and snapshot',
      () {
    final normalized = HomeHub.normalizeSettings({
      'cardColors': {'welcome': '123456'},
      'cardTextColors': {'welcome': 'FFFFFF', 'invalid': 'FFFFFF'},
      'cardIconColors': {'welcome': 'ABCDEF'},
      'cardBorderColors': {'welcome': '101010'},
      'cardGradientEnds': {'welcome': '654321'},
      'cardOpacity': {'welcome': .75, 'invalid': .5},
      'cardGradientAngles': {'welcome': 225},
    });
    expect((normalized['cardTextColors'] as Map)['welcome'], 'FFFFFF');
    expect((normalized['cardTextColors'] as Map).containsKey('invalid'), false);
    final snapshot = HomeLayout.snapshot(normalized);
    expect((snapshot['cardGradientEnds'] as Map)['welcome'], '654321');
    expect((snapshot['cardOpacity'] as Map)['welcome'], .75);
    expect((snapshot['cardGradientAngles'] as Map)['welcome'], 225);
  });

  test('invalid color data and out-of-range effects are discarded', () {
    final result = HomeHub.normalizeSettings({
      'cardTextColors': {'welcome': 'not-hex'},
      'cardOpacity': {'welcome': -1},
      'cardGradientAngles': {'welcome': 361},
    });
    expect(result['cardTextColors'], isEmpty);
    expect(result['cardOpacity'], isEmpty);
    expect(result['cardGradientAngles'], isEmpty);
  });

  test('contrast calculation and gradient orientation are deterministic', () {
    expect(
        HomeCardPalette.contrast(Colors.black, Colors.white), closeTo(21, .01));
    expect(HomeCardPalette.hex(const Color(0xFF123456)), '123456');
    final gradient = HomeCardPalette.advancedGradient(
        start: Colors.red, end: Colors.blue, intensity: 1, degrees: 90);
    expect(gradient, isNotNull);
    expect(gradient!.colors.last.toARGB32(), Colors.blue.toARGB32());
  });
}
