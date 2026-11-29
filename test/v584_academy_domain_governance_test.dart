import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_domain_governance.dart';

void main() {
  test('flags owner, outcomes, and draft content under published field', () {
    final result = AcademyDomainGovernance.audit([
      {'id': 'f', 'type': 'field', 'title': 'برمجة', 'status': 'published'},
      {
        'id': 'l',
        'type': 'lesson',
        'parentId': 'f',
        'status': 'draft',
        'outcome': ''
      },
    ]);
    final issues = result.single['issues'] as List<String>;
    expect(issues, contains('missing_scientific_owner'));
    expect(issues, contains('published_without_owner'));
    expect(issues, contains('missing_learning_outcomes'));
    expect(issues, contains('published_field_contains_unreviewed_content'));
    expect(result.single['readyForReview'], false);
  });

  test('flags duplicate fields with matching normalized names', () {
    final report = AcademyDomainGovernance.audit([
      {
        'id': 'f1',
        'type': 'field',
        'title': 'Science',
        'scientificOwner': 'Owner'
      },
      {
        'id': 'f2',
        'type': 'field',
        'title': ' science ',
        'scientificOwner': 'Owner'
      },
    ]);
    expect(report.length, 2);
    for (final row in report) {
      expect(row['issues'], contains('duplicate_field_title'));
    }
  });

  test('archived field with active descendants is not review-ready', () {
    final report = AcademyDomainGovernance.audit([
      {'id': 'f', 'type': 'field', 'title': 'X', 'archived': true},
      {'id': 'l', 'type': 'lesson', 'parentId': 'f', 'outcome': 'Learn'},
    ]);
    expect(report.single['issues'],
        contains('archived_field_has_active_children'));
    expect(report.single['readyForReview'], false);
  });

  test('export is deterministic and read-only', () {
    final nodes = <Map<String, dynamic>>[
      {'id': 'b', 'type': 'field', 'title': 'B', 'scientificOwner': 'Owner'},
      {'id': 'a', 'type': 'field', 'title': 'A', 'scientificOwner': 'Owner'},
    ];
    final before = nodes.map((n) => Map<String, dynamic>.from(n)).toList();
    final first = AcademyDomainGovernance.jsonExport(nodes);
    expect(first, AcademyDomainGovernance.jsonExport(nodes));
    expect(nodes, before);
    expect(first.indexOf('"id": "a"'), lessThan(first.indexOf('"id": "b"')));
  });
}
