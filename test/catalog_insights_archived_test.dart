import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/catalog/catalog_insights.dart';

void main() {
  test('الأرشيف لا يدخل إحصاء الإنجاز ولا يظهر في البحث العادي', () {
    final sections = <Map<String, dynamic>>[
      {
        'id': 's',
        'title': 'المكتبة',
        'children': [
          {'id': 'c', 'title': 'ملخصات'}
        ]
      }
    ];
    final records = <String, List<Map<String, dynamic>>>{
      CatalogInsights.workspaceKey('s', 'c'): [
        {'id': 'a', 'title': 'درس أول', 'status': 'done'},
        {
          'id': 'b',
          'title': 'درس مؤرشف',
          'status': 'new',
          'archivedAt': '2026-11-14T00:00:00Z'
        },
      ],
    };
    final summary = CatalogInsights.summarize(sections, records);
    expect(summary['total'], 1);
    expect(summary['done'], 1);
    expect(CatalogInsights.search(sections, records, query: 'درس').length, 1);
  });
}
