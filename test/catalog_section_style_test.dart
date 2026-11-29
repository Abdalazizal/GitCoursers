import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_visuals.dart';

void main() {
  test('sectionPosition reads the number from section ids', () {
    expect(CatalogVisuals.sectionPosition('section_01'), 1);
    expect(CatalogVisuals.sectionPosition('section_15'), 15);
    expect(CatalogVisuals.sectionPosition('section_01_item_02'), 1);
    expect(CatalogVisuals.sectionPosition('unknown'), 0);
  });

  test('each of the fifteen sections gets its own color', () {
    final colors = {
      for (var i = 1; i <= 15; i++)
        CatalogVisuals.sectionColor(
            {'id': 'section_${i.toString().padLeft(2, '0')}'}),
    };
    expect(colors.length, 15);
    expect(CatalogVisuals.sectionColor({'id': 'section_01'}),
        const Color(0xFFD4537E));
    expect(CatalogVisuals.sectionColor({'id': 'section_02'}),
        const Color(0xFF378ADD));
  });

  test('a saved section color wins over the palette', () {
    expect(CatalogVisuals.sectionColor({'id': 'section_03', 'color': '008E78'}),
        const Color(0xFF008E78));
  });

  test('colors cycle after the fifteenth section', () {
    expect(CatalogVisuals.sectionColor({'id': 'section_16'}),
        CatalogVisuals.sectionColor({'id': 'section_01'}));
  });

  test('each section shape follows the five-shape cycle', () {
    expect(
        CatalogVisuals.sectionShape({'id': 'section_01'}), isA<CircleBorder>());
    expect(CatalogVisuals.sectionShape({'id': 'section_02'}),
        isA<RoundedRectangleBorder>());
    expect(CatalogVisuals.sectionShape({'id': 'section_03'}),
        isA<BeveledRectangleBorder>());
    expect(CatalogVisuals.sectionShape({'id': 'section_04'}),
        isA<RoundedRectangleBorder>());
    expect(
        CatalogVisuals.sectionShape({'id': 'section_06'}), isA<CircleBorder>());
  });
}
