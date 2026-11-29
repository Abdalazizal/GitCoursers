import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_preferences.dart';

void main() {
  test('favorites round-trip without changing catalog records', () {
    final saved = CatalogPreferences.encode({'section_02', 'section_01'});
    expect(CatalogPreferences.validate(saved), isEmpty);
    expect(CatalogPreferences.favorites(saved), {'section_01', 'section_02'});
  });
  test('reject duplicate favorites and unknown singleton format', () {
    final records = CatalogPreferences.encode({'section_01'});
    records.first['favorites'] = ['section_01', 'section_01'];
    expect(CatalogPreferences.validate(records), isNotEmpty);
    expect(
        CatalogPreferences.validate([
          {'id': 'oops', 'title': 'x'}
        ]),
        isNotEmpty);
  });
}
