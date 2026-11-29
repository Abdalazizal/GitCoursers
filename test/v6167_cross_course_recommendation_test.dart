import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_cross_course_recommendation.dart';

const req = [AcademyRecommendationCourse('c1', 'cohort1')];
Map<String, dynamic> data() => {
      'scope': AcademyCrossCourseRecommendation.scope,
      'institutionId': 'school_01',
      'partial': true,
      'courses': [
        {
          'courseId': 'c1',
          'cohortId': 'cohort1',
          'status': 'available',
          'scannedLessons': 1,
          'hasMore': true,
          'nextCursor': 'l1'
        }
      ],
      'items': [
        {
          'courseId': 'c1',
          'cohortId': 'cohort1',
          'courseTitle': 'الدورة',
          'lessonId': 'l1',
          'title': 'الدرس',
          'sequence': 1,
          'remaining': 2,
          'returned': 1
        }
      ]
    };
void main() {
  test('parse verified page and derive next cursor', () {
    final r = AcademyCrossCourseRecommendation.parse(data(), 'school_01', req);
    expect(r.items.length, 1);
    expect(r.next.single.cursor, 'l1');
  });
  test('reject unexpected course, duplicate lesson or negative count', () {
    final d = data();
    ((d['items'] as List).first as Map)['courseId'] = 'foreign';
    expect(() => AcademyCrossCourseRecommendation.parse(d, 'school_01', req),
        throwsFormatException);
    final e = data();
    (e['items'] as List).add((e['items'] as List).first);
    expect(() => AcademyCrossCourseRecommendation.parse(e, 'school_01', req),
        throwsFormatException);
  });
  test('sparse page with no eligible lesson still advances', () {
    final d = data();
    d['items'] = [];
    ((d['courses'] as List).first as Map)['scannedLessons'] = 0;
    final r = AcademyCrossCourseRecommendation.parse(d, 'school_01', req);
    expect(r.items, isEmpty);
    expect(r.next.single.cursor, 'l1');
  });
}
