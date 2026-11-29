import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_insights.dart';

void main() {
  final sections = <Map<String, dynamic>>[
    {
      'id': 's1',
      'title': 'الكتب',
      'children': [
        {'id': 'a', 'title': 'مراجع'},
        {'id': 'b', 'title': 'ملخصات'}
      ]
    },
    {
      'id': 's2',
      'title': 'التجارب',
      'children': [
        {'id': 'x', 'title': 'مختبر'}
      ]
    },
  ];
  final records = <String, List<Map<String, dynamic>>>{
    'section_content_s1_a': [
      {'id': '1', 'title': 'كتاب رياضيات', 'status': 'done', 'tags': 'جبر'},
      {'id': '2', 'title': 'كتاب فيزياء', 'status': 'active'},
    ],
    'section_content_s2_x': [
      {'id': '3', 'title': 'تجربة', 'status': 'new'},
    ],
  };

  test('counts do not include invented records or dedicated module data', () {
    final value = CatalogInsights.summarize(sections, records);
    expect(value['total'], 3);
    expect(value['done'], 1);
    expect(value['active'], 1);
    expect(value['new'], 1);
  });

  test('search filters within a parent and matching status', () {
    final found = CatalogInsights.search(sections, records,
        query: 'كتاب', status: 'active', sectionId: 's1');
    expect(found, hasLength(1));
    expect(found.first['id'], '2');
    expect(found.first['_childId'], 'a');
  });

  test('CSV report includes BOM and correctly escaped sections', () {
    final csv =
        CatalogInsights.toCsv(CatalogInsights.summarize(sections, records));
    expect(csv.startsWith('\uFEFF'), true);
    expect(csv, contains('"الكتب","2","1","1"'));
  });
}
