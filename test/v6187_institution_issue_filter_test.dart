import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/administration/widgets/foundation_readiness_issue_filter.dart';

void main() {
  final issues = <Map>[
    {'section': 'weeks', 'code': 'duplicate_week_identity', 'id': 'w2'},
    {'section': 'catalog', 'code': 'catalog_parent_missing', 'id': 'p1'}
  ];
  const labels = {'weeks': 'الأسابيع', 'catalog': 'الهيكل الأكاديمي'};
  test('search matches Arabic section label and technical identifier', () {
    expect(
        FoundationReadinessIssueFilter.select(issues, labels, 'all', 'الأسابيع')
            .single['id'],
        'w2');
    expect(
        FoundationReadinessIssueFilter.select(issues, labels, 'all', 'P1')
            .single['id'],
        'p1');
  });
  test('section and text filters intersect', () {
    expect(FoundationReadinessIssueFilter.select(issues, labels, 'weeks', 'p1'),
        isEmpty);
    expect(FoundationReadinessIssueFilter.select(issues, labels, 'all', ''),
        hasLength(2));
  });
}
