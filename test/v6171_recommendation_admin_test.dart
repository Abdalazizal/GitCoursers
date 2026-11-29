import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_recommendation_admin_status.dart';

void main() {
  test(
      'admin count model preserves unavailable count and rejects impossible worker totals',
      () {
    final row = {
      'scope': 'institution_recommendation_stored_counts',
      'institutionId': 'instA',
      'counts': {
        'saved': 3,
        'expired': 1,
        'automatic': null,
        'scanning': 2,
        'complete': 1
      },
      'worker': {
        'lastTickMs': 100,
        'stats': {
          for (final k in AcademyRecommendationAdminStatus.statKeys) k: 0
        }
      }
    };
    expect(
        AcademyRecommendationAdminStatus.parse(row, 'instA')
            .counts['automatic'],
        isNull);
    expect(
        () => AcademyRecommendationAdminStatus.parse({
              ...row,
              'worker': {
                'lastTickMs': 100,
                'stats': {
                  for (final k in AcademyRecommendationAdminStatus.statKeys)
                    k: k == 'advanced' ? 1 : 0
                }
              }
            }, 'instA'),
        throwsFormatException);
  });
}
