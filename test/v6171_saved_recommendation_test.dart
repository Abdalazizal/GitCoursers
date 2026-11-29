import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_saved_recommendation_snapshot.dart';

void main() {
  final item = {
    'courseId': 'c1',
    'cohortId': 'h1',
    'lessonId': 'l1',
    'title': 'Lesson',
    'courseTitle': 'Course',
    'sequence': 1,
    'remaining': 2,
    'returned': 1,
    'state': 'done',
    'observedAtMs': 100
  };
  final row = {
    'jobId': 'j_${List.filled(32, 'a').join()}',
    'jobRevision': 2,
    'revision': 3,
    'createdAtMs': 100,
    'expiresAtMs': 86400100,
    'omitted': 0,
    'items': [item],
    'counts': {'open': 0, 'later': 0, 'done': 1, 'ignored': 0}
  };
  test('saved snapshot retains personal status', () {
    expect(AcademySavedRecommendationSnapshot.parse(row).items.single.state,
        'done');
  });
  test('rejects duplicate observations and mismatched summary', () {
    expect(
        () => AcademySavedRecommendationSnapshot.parse({
              ...row,
              'items': [item, item]
            }),
        throwsFormatException);
    expect(
        () => AcademySavedRecommendationSnapshot.parse({
              ...row,
              'counts': {'open': 1, 'later': 0, 'done': 0, 'ignored': 0}
            }),
        throwsFormatException);
  });
}
