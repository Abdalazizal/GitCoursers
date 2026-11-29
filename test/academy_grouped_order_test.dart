import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_units.dart';

Map<String, dynamic> row(String id,
        {String? parentId, int? sortOrder, String title = 'ع'}) =>
    {
      'id': id,
      'parentId': parentId,
      'title': title,
      if (sortOrder != null) 'sortOrder': sortOrder,
    };

void main() {
  final items = [
    row('u_a1', parentId: 'C1', sortOrder: 1, title: 'ب'),
    row('u_b0', parentId: 'C2', sortOrder: 0, title: 'أ'),
    row('u_a0', parentId: 'C1', sortOrder: 0, title: 'ج'),
    row('field'),
  ];

  test(
      'units of one course stay together; no parent comes first; order inside a group is kept',
      () {
    final sorted = [...items]..sort(AcademyUnits.compareGrouped);
    expect(
        sorted.map((n) => n['id']).toList(), ['field', 'u_a0', 'u_a1', 'u_b0']);
  });

  test('the curriculum order mode uses the same grouping', () {
    final sorted = AcademyCurriculum.sortItems(items, 'order');
    expect(
        sorted.map((n) => n['id']).toList(), ['field', 'u_a0', 'u_a1', 'u_b0']);
  });

  test('sibling order is unchanged for compareOrder itself', () {
    expect(AcademyUnits.compareOrder(items[2], items[0]), lessThan(0));
  });
}
