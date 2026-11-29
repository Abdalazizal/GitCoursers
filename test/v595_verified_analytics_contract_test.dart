import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_verified_analytics_cloud.dart';

void main() {
  final now = DateTime.utc(2026, 11, 19, 10);
  Map<String, dynamic> sample() => {
        'schemaVersion': 1,
        'scope': 'institution',
        'source': 'verified_academy_evidence',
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
              'students': 7,
              'assessments': 7,
              'passedAssessments': 6,
              'achievements': 5,
              'averageScore': 84.5
            }
          },
        ],
        'specializations': <Map<String, dynamic>>[
          <String, dynamic>{
            'id': 'spec_1',
            'title': 'الفيزياء',
            'fieldId': 'field_1',
            'status': 'suppressed',
            'metrics': null
          },
        ],
      };
  test('strict server-only institutional result preserves suppression', () {
    final result =
        AcademyVerifiedAnalyticsReport.parse(sample(), 'school_01', now: now);
    expect(result.fields.single['metrics']['students'], 7);
    expect(result.specializations.single['metrics'], isNull);
  });
  test('rejects different institution or client-produced source', () {
    expect(
        () => AcademyVerifiedAnalyticsReport.parse(sample(), 'school_02',
            now: now),
        throwsFormatException);
    final wrong = sample()..['source'] = 'stage3_lesson_progress';
    expect(
        () =>
            AcademyVerifiedAnalyticsReport.parse(wrong, 'school_01', now: now),
        throwsFormatException);
  });
  test('rejects stale, partial, and disclosed small cohort', () {
    final stale = sample()..['asOf'] = '2026-01-01T00:00:00.000Z';
    expect(
        () =>
            AcademyVerifiedAnalyticsReport.parse(stale, 'school_01', now: now),
        throwsFormatException);
    final partial = sample()..['partial'] = true;
    expect(
        () => AcademyVerifiedAnalyticsReport.parse(partial, 'school_01',
            now: now),
        throwsFormatException);
    final leaked = sample();
    (leaked['specializations'] as List).single['metrics'] = {'students': 3};
    expect(
        () =>
            AcademyVerifiedAnalyticsReport.parse(leaked, 'school_01', now: now),
        throwsFormatException);
  });
}
