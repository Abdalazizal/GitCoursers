import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domains.dart';

/// Section 02 item 01 (المجالات): empty-curriculum and rounding rules checked by hand.
void main() {
  test('indicators of an empty curriculum are all zero, not a division error',
      () {
    expect(AcademyDomains.indicators(const [], const []), {
      'total': 0,
      'reviewedPercent': 0,
      'outcomePercent': 0,
      'publishedTracks': 0,
      'orphans': 0,
      'circularLinks': 0,
    });
  });

  test(
      'reviewed share is truncated, so 2 of 3 approved or published shows 66 percent',
      () {
    final nodes = <Map<String, dynamic>>[
      {
        'id': 'a',
        'type': 'track',
        'title': 'أ',
        'status': 'approved',
        'parentId': null
      },
      {
        'id': 'b',
        'type': 'track',
        'title': 'ب',
        'status': 'draft',
        'parentId': null
      },
      {
        'id': 'c',
        'type': 'track',
        'title': 'ج',
        'status': 'published',
        'parentId': null
      },
    ];
    expect(AcademyDomains.indicators(nodes, const []), {
      'total': 3,
      'reviewedPercent': 66,
      'outcomePercent': 0,
      'publishedTracks': 1,
      'orphans': 0,
      'circularLinks': 0,
    });
  });

  test(
      'fields with an empty title are never grouped as duplicates or treated as conflicts',
      () {
    final nodes = <Map<String, dynamic>>[
      {
        'id': 'f1',
        'type': 'field',
        'title': '',
        'parentId': null,
        'createdAt': '2026-01-01'
      },
      {
        'id': 'f2',
        'type': 'field',
        'title': '',
        'parentId': null,
        'createdAt': '2026-01-02'
      },
    ];
    expect(AcademyDomains.duplicateGroups(nodes), isEmpty);
    expect(AcademyDomains.createConflict(nodes, title: '', parentId: null),
        isNull);
  });
}
