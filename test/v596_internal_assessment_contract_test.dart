import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_verified_analytics_cloud.dart';

void main() {
  final now = DateTime.utc(2026, 11, 19, 12);
  Map<String, dynamic> report() => {
        'schemaVersion': 2,
        'scope': 'institution',
        'source': 'institutional_approved_evidence',
        'institutionId': 'school_01',
        'asOf': now.toIso8601String(),
        'partial': false,
        'status': 'available',
        'suppressionMinimum': 5,
        'fields': [
          {
            'id': 'field_1',
            'title': 'العلوم',
            'status': 'available',
            'metrics': {
              'students': 5,
              'assessments': 5,
              'passedAssessments': 4,
              'achievements': 1,
              'averageScore': 82.6
            }
          }
        ],
        'specializations': [
          <String, dynamic>{
            'id': 'spec_1',
            'fieldId': 'field_1',
            'title': 'الفيزياء',
            'status': 'suppressed',
            'metrics': null
          }
        ],
      };
  test('new source combines only server-approved institutional evidence', () {
    final result =
        AcademyVerifiedAnalyticsReport.parse(report(), 'school_01', now: now);
    expect(result.fields.single['metrics']['assessments'], 5);
    expect(result.specializations.single['metrics'], isNull);
  });
  test('reject unsupported or locally fabricated evidence sources', () {
    final wrong = report()..['source'] = 'lesson_progress';
    expect(
        () =>
            AcademyVerifiedAnalyticsReport.parse(wrong, 'school_01', now: now),
        throwsFormatException);
    final v2Wrong = report()..['schemaVersion'] = 1;
    expect(
        () => AcademyVerifiedAnalyticsReport.parse(v2Wrong, 'school_01',
            now: now),
        throwsFormatException);
  });
  test('rejects disclosed student cohort and mismatched institution', () {
    final leaked = report();
    (leaked['specializations'] as List).first['metrics'] = {'students': 4};
    expect(
        () =>
            AcademyVerifiedAnalyticsReport.parse(leaked, 'school_01', now: now),
        throwsFormatException);
    expect(
        () => AcademyVerifiedAnalyticsReport.parse(report(), 'other_school',
            now: now),
        throwsFormatException);
  });
}
