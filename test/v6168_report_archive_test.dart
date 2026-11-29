import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_report_archive.dart';

void main() {
  test('archive entry requires exact ID digest period and time', () {
    final row = {
      'id': 'r_${List.filled(32, 'a').join()}',
      'digest': List.filled(64, 'b').join(),
      'days': 30,
      'reason': 'Documented review',
      'createdAtMs': 200,
      'toMs': 100,
      'partial': false
    };
    expect(AcademyReportArchiveEntry.parse(row, 30).partial, false);
    expect(
        () => AcademyReportArchiveEntry.parse(row, 7), throwsFormatException);
    expect(
        () => AcademyReportArchiveEntry.parse({...row, 'createdAtMs': 1}, 30),
        throwsFormatException);
  });
}
