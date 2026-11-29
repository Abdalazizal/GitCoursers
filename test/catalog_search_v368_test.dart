import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_search.dart';

void main() {
  final catalog = <Map<String, dynamic>>[
    {
      'id': 'section_02',
      'title': 'الأكاديمية',
      'enabled': true,
      'children': [
        {
          'id': 'section_02_item_01',
          'title': 'الرياضيات والبرمجة',
          'description': 'مناهج التخصصات',
          'enabled': true
        },
        {'id': 'section_02_item_02', 'title': 'درس مخفي', 'enabled': false},
      ]
    },
    {
      'id': 'section_07',
      'title': 'المكتبة',
      'children': [
        {'id': 'section_07_item_01', 'title': 'قارئ الكتب'},
      ]
    },
    {
      'id': 'section_12',
      'title': 'قسم خاص',
      'enabled': false,
      'children': [
        {'id': 'hidden', 'title': 'معلومات مخفية'}
      ]
    },
  ];

  test('Arabic search ignores diacritics and normalizes alef', () {
    expect(CatalogSearch.normalize(' إِكْتِشَافُ '), 'اكتشاف');
    expect(CatalogSearch.find(catalog, 'الاكاديمية').single.sectionId,
        'section_02');
    expect(CatalogSearch.find(catalog, 'مَناهِج البرمجة').single.childId,
        'section_02_item_01');
    expect(CatalogSearch.find(catalog, 'مناهج التخصصات').single.childId,
        'section_02_item_01');
  });

  test('never exposes hidden modules or disabled parent', () {
    expect(CatalogSearch.find(catalog, 'مخفي'), isEmpty);
    expect(CatalogSearch.find(catalog, 'قسم خاص'), isEmpty);
    expect(CatalogSearch.find(catalog, 'قارئ الكتب').single.sectionId,
        'section_07');
  });

  test('empty search and safe limits never index arbitrary records', () {
    expect(CatalogSearch.find(catalog, ''), isEmpty);
    expect(CatalogSearch.find(catalog, 'ال', limit: 0), isEmpty);
    expect(CatalogSearch.find(catalog, 'ال', limit: 1), hasLength(1));
  });
}
