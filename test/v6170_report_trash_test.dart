import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_trash.dart';

void main() {
  final id = 'r_${List.filled(32, 'a').join()}',
      hash = List.filled(64, 'a').join();
  final row = {
    'schema': 1,
    'id': id,
    'institutionId': 'instA',
    'days': 30,
    'digest': hash,
    'snapshotDigest': hash,
    'reason': 'Documented report transfer',
    'removedBy': 'root',
    'removedAtMs': 1800000000000,
    'createdAtMs': 1799000000000,
    'purgeEligibleAtMs': 1800000000000 + 30 * 86400000,
    'partial': false,
    'purgePending': false,
    'purge': null
  };
  test('trash row verifies scope and retention date', () {
    expect(AcademyReportTrashEntry.parse(row, 'instA', 30).id, id);
    expect(() => AcademyReportTrashEntry.parse(row, 'instB', 30),
        throwsFormatException);
    expect(
        () => AcademyReportTrashEntry.parse(
            {...row, 'purgeEligibleAtMs': 0}, 'instA', 30),
        throwsFormatException);
  });
  test('page refuses duplicate rows', () {
    expect(
        () => AcademyReportTrashPage.parse({
              'scope': 'institution_report_trash',
              'institutionId': 'instA',
              'items': [row, row],
              'nextCursor': null
            }, 'instA', 30),
        throwsFormatException);
  });
}
