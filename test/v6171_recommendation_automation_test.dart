import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_recommendation_automation.dart';

void main() {
  test('automation response validates institution and failure limits', () {
    final id = 'j_${List.filled(32, 'a').join()}';
    final r = {
      'scope': 'own_recommendation_automation',
      'institutionId': 'instA',
      'allowed': true,
      'currentJobId': id,
      'control': {
        'jobId': id,
        'revision': 1,
        'enabled': true,
        'nextRunMs': 100,
        'failures': 0,
        'outcome': 'queued'
      }
    };
    expect(
        AcademyRecommendationAutomationResponse.parse(r, 'instA')
            .control!
            .enabled,
        true);
    expect(() => AcademyRecommendationAutomationResponse.parse(r, 'instB'),
        throwsFormatException);
    expect(
        () => AcademyRecommendationAutomationResponse.parse({
              ...r,
              'control': {...r['control'] as Map, 'failures': 4}
            }, 'instA'),
        throwsFormatException);
  });
}
