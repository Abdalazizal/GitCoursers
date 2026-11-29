import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/enterprise/enterprise_draft_contract.dart';

void main() {
  test('typed contract fields reject invalid addresses, numbers and dates', () {
    expect(EnterpriseDraftContract.fieldIssue('number', 'NaN'), isNotNull);
    expect(EnterpriseDraftContract.fieldIssue('number', '-12.5'), isNull);
    expect(EnterpriseDraftContract.fieldIssue('url', 'javascript:alert(1)'),
        isNotNull);
    expect(
        EnterpriseDraftContract.fieldIssue(
            'url', 'https://academy.example/study'),
        isNull);
    expect(EnterpriseDraftContract.fieldIssue('email', 'x@y'), isNotNull);
    expect(EnterpriseDraftContract.fieldIssue('date', 'not-a-date'), isNotNull);
    expect(EnterpriseDraftContract.fieldIssue('boolean', 'maybe'), isNotNull);
  });
  test(
      'local draft record requires valid fields and unique primary business ID',
      () {
    final fields = <Map<String, dynamic>>[
      {'key': 'organization_id', 'type': 'text'},
      {'key': 'budget', 'type': 'number'},
    ];
    final current = <Map<String, dynamic>>[
      {
        'id': 'local-1',
        'values': {'organization_id': 'org-1'},
        'archivedAt': null
      },
    ];
    final invalid = EnterpriseDraftContract.validate(
        title: 'مؤسسة ثانية',
        status: 'draft',
        values: {'organization_id': 'org-1', 'budget': 'oops'},
        fields: fields,
        existing: current);
    expect(invalid.length, 2);
    final valid = EnterpriseDraftContract.validate(
        title: 'مؤسسة جديدة',
        status: 'in_review',
        values: {'organization_id': 'org-2', 'budget': '125'},
        fields: fields,
        existing: current);
    expect(valid, isEmpty);
    final self = EnterpriseDraftContract.validate(
        title: 'تعديل',
        status: 'accepted_local',
        values: {'organization_id': 'org-1', 'budget': '20'},
        fields: fields,
        existing: current,
        editingId: 'local-1');
    expect(self, isEmpty);
  });
}
