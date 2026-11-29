import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_recommendation_policy.dart';
import 'package:smart_horizons_academy/core/academy/academy_recommendation_quota.dart';

void main() {
  test('policy parses bounded independent settings', () {
    final p = AcademyRecommendationPolicy.parse({
      'revision': 1,
      'enabled': true,
      'dailyStarts': 3,
      'retentionDays': 7,
      'automaticAllowed': false
    });
    expect(p.automaticAllowed, false);
    expect(
        () => AcademyRecommendationPolicy.parse({
              'revision': 0,
              'enabled': true,
              'dailyStarts': 11,
              'retentionDays': 7,
              'automaticAllowed': false
            }),
        throwsFormatException);
  });
  test('quota clamps remaining when policy decreases', () {
    expect(
        AcademyRecommendationQuota.parse(
                {'used': 5, 'limit': 2, 'remaining': 0, 'resetsAtMs': 86400000})
            .remaining,
        0);
    expect(
        () => AcademyRecommendationQuota.parse(
            {'used': 5, 'limit': 2, 'remaining': 1, 'resetsAtMs': 86400000}),
        throwsFormatException);
  });
}
