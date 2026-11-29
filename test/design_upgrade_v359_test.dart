import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_visuals.dart';
import 'package:smart_horizons_academy/core/catalog/section_style.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('first and child sections have meaningful icons', () {
    expect(CatalogVisuals.forEntry({'id': 'section_01', 'title': 'الرئيسية'}),
        Icons.home_outlined);
    expect(
        CatalogVisuals.forEntry(
            {'id': 'section_01_item_04', 'title': 'خطة اليوم'}),
        Icons.today_outlined);
    expect(
        CatalogVisuals.forEntry({'id': 'custom', 'title': 'إدارة الاختبارات'}),
        Icons.assignment_turned_in_outlined);
  });
  test('section density and style reject invalid choices', () {
    final style = SectionStyle.normalize({
      'layout': 'bad',
      'density': 'ultra',
      'cardStyle': 'tinted',
      'columns': 99,
      'secondaryColor': 'not-hex'
    });
    expect(style['layout'], 'grid');
    expect(style['density'], 'ultra');
    expect(style['cardStyle'], 'tinted');
    expect(style['columns'], 0);
    expect(style.containsKey('secondaryColor'), false);
    expect(SectionStyle.effectiveColumns(330, 4), 1);
  });
  test('home designer stores icons, titles, widths, cards and spacing', () {
    final settings = HomeHub.normalizeSettings({
      'layoutDensity': 'airy',
      'layoutColumns': 4,
      'layoutGap': 16,
      'cardIcons': {'welcome': 'star', 'bad': 'home'},
      'cardTitles': {'today': 'خطتي', 'bad': 'x'},
      'cardStyles': {'welcome': 'outlined', 'today': 'bad'},
      'cardCorners': {'welcome': 27, 'today': 100},
    });
    expect(settings['layoutDensity'], 'airy');
    expect(settings['layoutColumns'], 4);
    expect(settings['layoutGap'], 16);
    expect(settings['cardIcons'], {'welcome': 'star'});
    expect(settings['cardTitles'], {'today': 'خطتي'});
    expect(settings['cardStyles'], {'welcome': 'outlined'});
    expect(settings['cardCorners'], {'welcome': 27});
    final stored = HomeLayout.normalizeSavedLayouts(
        {'أكاديمي': HomeLayout.snapshot(settings)});
    expect((stored['أكاديمي'] as Map)['cardTitles'], {'today': 'خطتي'});
  });
}
