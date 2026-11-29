import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_alert.dart';

void main() {
  final row = {
    'schema': 1,
    'id': 'h_${List.filled(32, 'a').join()}',
    'institutionId': 'instA',
    'days': 30,
    'digest': List.filled(64, 'a').join(),
    'revision': 1,
    'status': 'failed',
    'atMs': 1800000000000,
    'snapshotId': null,
    'acknowledged': false,
    'ack': null
  };
  test('alert validates status and acknowledgement', () {
    expect(AcademyReportAlert.parse(row, 'instA', 30).acknowledged, false);
    expect(
        () =>
            AcademyReportAlert.parse({...row, 'status': 'saved'}, 'instA', 30),
        throwsFormatException);
    expect(
        () => AcademyReportAlert.parse(
            {...row, 'acknowledged': true}, 'instA', 30),
        throwsFormatException);
  });
  test('unreviewed filter refuses reviewed record', () {
    final ack = {
      ...row,
      'acknowledged': true,
      'ack': {
        'actor': 'root',
        'atMs': 1800000000001,
        'reason': 'Reviewed issue'
      }
    };
    expect(
        () => AcademyReportAlertPage.parse({
              'scope': 'institution_report_alerts',
              'institutionId': 'instA',
              'days': 30,
              'items': [ack],
              'nextCursor': null
            }, 'instA', 30, true),
        throwsFormatException);
  });
}
