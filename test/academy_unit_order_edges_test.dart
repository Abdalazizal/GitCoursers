import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_units.dart';

/// Section 02 item 06 (الوحدات): ordering with archived siblings and field limits, checked by hand.
void main() {
  final units = <Map<String, dynamic>>[
    {
      'id': 'u1',
      'type': 'unit',
      'parentId': 'c',
      'title': 'أ',
      'sortOrder': 0,
      'archived': false
    },
    {
      'id': 'u2',
      'type': 'unit',
      'parentId': 'c',
      'title': 'ب',
      'sortOrder': 1,
      'archived': true
    },
    {
      'id': 'u3',
      'type': 'unit',
      'parentId': 'c',
      'title': 'ج',
      'sortOrder': 2,
      'archived': false
    },
  ];

  test(
      'an archived sibling does not count, so the live units renumber from zero',
      () {
    // Live order is u1, u3. Moving u3 up puts it first; the archived u2 keeps its stored order.
    final result = AcademyUnits.shift(units, 'u3', -1);
    Map<String, dynamic> byId(String id) =>
        result.firstWhere((n) => n['id'] == id);
    expect(byId('u3')['sortOrder'], 0);
    expect(byId('u1')['sortOrder'], 1);
    expect(byId('u2')['sortOrder'], 1);
  });

  test('a lesson cannot be moved as if it were a unit', () {
    final mixed = [
      {
        'id': 'l1',
        'type': 'lesson',
        'parentId': 'c',
        'title': 'درس',
        'archived': false
      },
    ];
    expect(() => AcademyUnits.shift(mixed, 'l1', -1), throwsFormatException);
  });

  test(
      'units without a stored position come after positioned ones, then sort by title',
      () {
    final positioned = {'title': 'ب', 'sortOrder': 0};
    final unpositioned = {'title': 'أ'};
    expect(AcademyUnits.compareOrder(positioned, unpositioned), lessThan(0));

    final later = {'title': 'ب'};
    final earlier = {'title': 'أ'};
    expect(AcademyUnits.compareOrder(later, earlier), greaterThan(0));
  });

  test(
      'a negative position is refused, and a final assessment name of exactly 120 characters is allowed',
      () {
    expect(
        AcademyUnits.fieldIssues({'id': 'u1', 'type': 'unit', 'sortOrder': -1}),
        ['ترتيب الوحدة غير صالح: u1']);
    expect(
        AcademyUnits.fieldIssues(
            {'id': 'u1', 'type': 'unit', 'finalAssessment': 'x' * 120}),
        isEmpty);
    expect(
        AcademyUnits.fieldIssues(
            {'id': 'u1', 'type': 'unit', 'finalAssessment': 'x' * 121}),
        ['اسم الاختبار الختامي غير صالح: u1']);
  });
}
