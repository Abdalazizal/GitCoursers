import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_dual_governance.dart';

void main() {
  final sample = <Map<String, dynamic>>[
    {
      'id': 'f',
      'type': 'field',
      'title': 'التقنية',
      'archived': false,
      'status': 'draft',
      'scientificOwner': 'فريق الجودة'
    },
    {
      'id': 'd',
      'type': 'discipline',
      'title': 'البرمجة',
      'parentId': 'f',
      'archived': false,
      'status': 'draft',
      'academicOwner': 'رئيس القسم'
    },
    {
      'id': 't',
      'type': 'track',
      'title': 'مسار',
      'parentId': 'd',
      'archived': false,
      'status': 'draft'
    },
  ];
  test('joint report includes fields and specializations', () {
    final report = AcademyDualGovernance.export(sample);
    expect(report['total'], 2);
    expect((report['records'] as List).any((r) => r['kind'] == 'discipline'),
        true);
  });
  test('archive preview detects active descendants transitively', () {
    final result = AcademyDualGovernance.archivePreview(sample, 'f');
    expect(result['allowed'], false);
    expect(result['descendants'], containsAll(['d', 't']));
  });
  test('archive preview rejects unknown IDs', () {
    expect(AcademyDualGovernance.archivePreview(sample, 'unknown')['allowed'],
        false);
  });
  test('filter is stable and respects kind title', () {
    final rows = AcademyDualGovernance.rows(sample, query: 'البرمجة');
    expect(rows.length, 1);
    expect(rows.single['id'], 'd');
  });
}
