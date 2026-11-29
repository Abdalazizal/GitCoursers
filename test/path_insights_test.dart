import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/path_insights.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'p', 'title': 'مسار', 'level': 2, 'parentId': ''},
    {'id': 'c', 'title': 'دورة', 'level': 3, 'parentId': 'p'},
    {'id': 'l', 'title': 'درس', 'level': 5, 'parentId': 'c'},
    {'id': 'a', 'title': 'نشاط', 'level': 6, 'parentId': 'c'},
    {'id': 'other', 'title': 'درس آخر', 'level': 5, 'parentId': ''},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'l', 'status': 2},
    {'id': 'a', 'status': 1},
  ];
  test('path summary excludes unrelated nodes and root', () {
    expect(PathInsights.summary(nodes, progress, 'p'),
        {'total': 3, 'completed': 1, 'active': 1, 'remaining': 1});
  });
  test('priority selection prefers active items and excludes completed', () {
    final result = PathInsights.priorities(nodes, progress, rootId: 'p');
    expect(result.map((n) => n['id']), ['a']);
  });
  test('empty path does not divide by zero', () {
    expect(PathInsights.summary(nodes, progress, 'l')['total'], 0);
  });
}
