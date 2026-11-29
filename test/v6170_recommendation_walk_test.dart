import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_recommendation_walk_job.dart';
import 'package:smart_horizons_academy/core/academy/academy_recommendation_walk_result.dart';

void main() {
  final job = {
    'id': 'j_${List.filled(32, 'a').join()}',
    'revision': 2,
    'status': 'scanning',
    'startedAtMs': 1800000000000,
    'expiresAtMs': 1800086400000,
    'counts': {
      'steps': 1,
      'directoryPages': 1,
      'lessonPages': 0,
      'lessons': 0,
      'courseContexts': 0,
      'unavailable': 0
    }
  };
  test('job counts require consistent bounded state', () {
    expect(AcademyRecommendationWalkJob.parse(job).scanning, true);
    expect(() => AcademyRecommendationWalkJob.parse({...job, 'expiresAtMs': 1}),
        throwsFormatException);
    expect(
        () => AcademyRecommendationWalkJob.parse({
              ...job,
              'counts': {
                'steps': 1,
                'directoryPages': 2,
                'lessonPages': 0,
                'lessons': 0,
                'courseContexts': 0,
                'unavailable': 0
              }
            }),
        throwsFormatException);
  });
  test('result refuses cross institution and recommendations on directory step',
      () {
    final r = {
      'scope': 'own_recommendation_walk',
      'institutionId': 'instA',
      'job': job,
      'stage': 'cohorts',
      'status': 'advanced',
      'items': []
    };
    expect(AcademyRecommendationWalkResult.parse(r, 'instA').job?.revision, 2);
    expect(() => AcademyRecommendationWalkResult.parse(r, 'instB'),
        throwsFormatException);
    expect(
        () => AcademyRecommendationWalkResult.parse({
              ...r,
              'items': [{}]
            }, 'instA'),
        throwsFormatException);
  });
}
