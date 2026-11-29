import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_retention.dart';

void main() {
  final digest = List.filled(64, 'a').join(),
      id = 'r_${List.filled(32, 'b').join()}',
      protected = 'r_${List.filled(32, 'c').join()}';
  final row = {'id': id, 'digest': digest, 'createdAtMs': 100};
  final plan = {
    'institutionId': 'instA',
    'days': 30,
    'revision': 1,
    'cutoffMs': 200,
    'protectedId': protected,
    'digest': digest,
    'more': false,
    'items': [row]
  };
  Map<String, dynamic> data(Map p) => {
        'scope': 'institution_report_retention',
        'institutionId': 'instA',
        'days': 30,
        'plan': p
      };
  test('retention displays exact IDs and cutoff', () {
    final p = AcademyReportRetentionPlan.parse(data(plan), 'instA', 30);
    expect(p.items.single.id, id);
    expect(p.protectedId, protected);
  });
  test('retention rejects protected IDs, newer rows and duplicates', () {
    for (final bad in [
      [
        {...row, 'id': protected}
      ],
      [
        {...row, 'createdAtMs': 201}
      ],
      [row, row]
    ]) {
      expect(
          () => AcademyReportRetentionPlan.parse(
              data({...plan, 'items': bad}), 'instA', 30),
          throwsFormatException);
    }
  });
}
