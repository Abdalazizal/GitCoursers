import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';

// Hand-computed fixture (sortOrder is the curriculum order):
//   b: 'ألف' draft,     sortOrder 1, updated 2026-01-05
//   a: 'باء' published, sortOrder 2, updated 2026-01-03
//   c: 'جيم' approved,  sortOrder 3, updated 2026-01-01
//   d: 'ألف' published, sortOrder 4, updated value is not a date
void main() {
  final rows = <Map<String, dynamic>>[
    {
      'id': 'a',
      'title': 'باء',
      'status': 'published',
      'sortOrder': 2,
      'updatedAt': '2026-01-03T00:00:00Z'
    },
    {
      'id': 'b',
      'title': 'ألف',
      'status': 'draft',
      'sortOrder': 1,
      'updatedAt': '2026-01-05T00:00:00Z'
    },
    {
      'id': 'c',
      'title': 'جيم',
      'status': 'approved',
      'sortOrder': 3,
      'updatedAt': '2026-01-01T00:00:00Z'
    },
    {
      'id': 'd',
      'title': 'ألف',
      'status': 'published',
      'sortOrder': 4,
      'updatedAt': 'not a date'
    },
  ];

  List<String> ids(String mode) => [
        for (final row in AcademyCurriculum.sortItems(rows, mode))
          row['id'] as String,
      ];

  test('order mode follows sortOrder', () {
    expect(ids('order'), ['b', 'a', 'c', 'd']);
    expect(ids('unknown'), ['b', 'a', 'c', 'd']);
  });

  test('title mode uses normalised Arabic and breaks ties by curriculum order',
      () {
    // 'الف' (b, d tie -> b first) < 'باء' < 'جيم'
    expect(ids('title'), ['b', 'd', 'a', 'c']);
  });

  test('updated mode is newest first; an invalid date counts as oldest', () {
    // Jan 5 (b), Jan 3 (a), Jan 1 (c), invalid (d)
    expect(ids('updated'), ['b', 'a', 'c', 'd']);
  });

  test('status mode follows the workflow order and ties by curriculum order',
      () {
    // draft (b), approved (c), then published: a before d by sortOrder
    expect(ids('status'), ['b', 'c', 'a', 'd']);
  });

  test('sorting does not mutate the input list', () {
    final before = [for (final row in rows) row['id']];
    AcademyCurriculum.sortItems(rows, 'title');
    expect([for (final row in rows) row['id']], before);
  });

  test('every offered sort mode is handled', () {
    expect(AcademyCurriculum.sortModes.keys.toList(),
        ['order', 'title', 'updated', 'status']);
  });
}
