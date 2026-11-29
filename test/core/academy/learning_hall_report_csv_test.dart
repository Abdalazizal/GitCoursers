import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/learning_hall_report_csv.dart';

void main() {
  final report = <String, dynamic>{
    'scope': 'private_non_official_cohort',
    'suppressed': false,
    'denominator': 10,
    'observedStudents': 8,
    'startedStudents': 7,
    'startedPercent': 70,
    'nearEndStudents': 4,
    'nearEndPercent': 40,
    'meanObservedPositionPercent': 55.5,
  };
  test('exports aggregate values only with disclaimer', () {
    final csv = buildLearningHallCohortCsv(report);
    expect(csv, contains('"denominator","10"'));
    expect(csv, contains('private_non_official_cohort'));
    expect(csv, isNot(contains('studentUid')));
  });
  test('refuses suppressed or small cohorts', () {
    expect(() => buildLearningHallCohortCsv({...report, 'suppressed': true}),
        throwsFormatException);
    expect(() => buildLearningHallCohortCsv({...report, 'denominator': 4}),
        throwsFormatException);
  });
  test('refuses malformed metrics', () {
    expect(() => buildLearningHallCohortCsv({...report, 'nearEndStudents': 11}),
        throwsFormatException);
    expect(
        () => buildLearningHallCohortCsv(
            {...report, 'startedPercent': double.nan}),
        throwsFormatException);
  });
}
