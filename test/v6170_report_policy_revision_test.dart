import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_policy_revision.dart';

void main() {
  final row = {
    'schema': 1,
    'institutionId': 'instA',
    'days': 30,
    'revision': 1,
    'action': 'save',
    'sourceRevision': null,
    'actor': 'root',
    'atMs': 1800000000000,
    'reason': 'Save approved policy',
    'config': {
      'enabled': true,
      'intervalDays': 7,
      'retentionDays': 30,
      'minuteOfDayUtc': 60
    },
    'digest': List.filled(64, 'a').join()
  };
  test('policy history validates clock and scope', () {
    expect(
        AcademyReportPolicyRevision.parse(row, 'instA', 30).minuteOfDayUtc, 60);
    expect(
        () => AcademyReportPolicyRevision.parse({
              ...row,
              'config': {
                'enabled': true,
                'intervalDays': 7,
                'retentionDays': 30,
                'minuteOfDayUtc': 1440
              }
            }, 'instA', 30),
        throwsFormatException);
    expect(() => AcademyReportPolicyRevision.parse(row, 'instB', 30),
        throwsFormatException);
  });
}
