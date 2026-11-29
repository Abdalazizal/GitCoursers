import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course_progress_cloud.dart';

void main() {
  Map<String, dynamic> valid() {
    return <String, dynamic>{
      'courseId': 'course_1',
      'courseTitle': 'دورة',
      'cohortId': 'cohort_1',
      'mode': 'student',
      'scope': AcademyCourseProgressCloud.scope,
      'paginationNotice': 'only_loaded_page_not_entire_course',
      'pageSize': 2,
      'pageCount': 1,
      'hasMore': false,
      'nextCursor': null,
      'pageMetrics': {
        'publishedActivities': 2,
        'publishedAssignments': 1,
        'publishedQuizzes': 1,
        'participatedActivities': 1,
        'lessonsWithParticipation': 1,
        'lessonsAllActivitiesParticipated': 0,
        'practiceBestPercentageSum': 50,
        'practiceBestPercentageCount': 1,
      },
      'lessons': [
        {
          'lessonId': 'lesson_1',
          'title': 'درس',
          'unitId': 'unit_1',
          'sequence': 1,
          'durationSeconds': 35,
          'scope': 'student_formative_evidence',
          'nextSteps': [],
          'metrics': {
            'publishedAssignments': 1,
            'submittedAssignments': 0,
            'returnedAssignments': 0,
            'reviewedAssignments': 0,
            'publishedQuizzes': 1,
            'attemptedQuizzes': 1,
            'totalPublishedActivities': 2,
            'participatedActivities': 1,
            'participationPercent': 50,
            'averageBestPracticePercent': 50,
          },
        }
      ],
    };
  }

  test('valid page reports audited formative participation', () {
    final parsed = AcademyCourseProgressCloud.parse(valid(),
        courseId: 'course_1', mode: 'student', cohortId: 'cohort_1');
    expect(parsed, isNotNull);
    expect(
        AcademyCourseProgressCloud.summarize(
            [parsed!])['participatedActivities'],
        1);
  });
  test('recognition is private and must match the audited page', () {
    final page = valid();
    page['recognition'] = {
      'scope': 'private_formative_loaded_page_only',
      'points': 10,
      'badges': ['first_participation']
    };
    expect(
        AcademyCourseProgressCloud.parse(page,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNotNull);
    page['recognition']['points'] = 100;
    expect(
        AcademyCourseProgressCloud.parse(page,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNull);
  });
  test('configured award validates points and policy changes', () {
    final page = valid();
    page['recognitionPolicy'] = {
      ...AcademyCourseProgressCloud.defaultPolicy,
      'revision': 2,
      'pointsPerActivity': 50,
      'pointsPerLevel': 25,
      'firstBadge': false
    };
    page['configuredRecognition'] = {
      'points': 50,
      'level': 3,
      'pointsToNext': 25,
      'badges': []
    };
    expect(
        AcademyCourseProgressCloud.parse(page,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNotNull);
    expect(AcademyCourseProgressCloud.samePolicy(valid(), page), isFalse);
    page['configuredRecognition']['level'] = 100;
    expect(
        AcademyCourseProgressCloud.parse(page,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNull);
  });
  test('reject mismatched student cohort', () {
    expect(
        AcademyCourseProgressCloud.parse(valid(),
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_2'),
        isNull);
  });
  test('reject fake percentages and pagination', () {
    final forged = valid();
    (forged['lessons'] as List).first['metrics']['participationPercent'] = 100;
    expect(
        AcademyCourseProgressCloud.parse(forged,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNull);
    final broken = valid();
    broken['hasMore'] = true;
    broken['nextCursor'] = 'wrong';
    expect(
        AcademyCourseProgressCloud.parse(broken,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNull);
  });
  test('accept a sparse gated page with a forward catalog cursor', () {
    final page = valid();
    page['hasMore'] = true;
    page['nextCursor'] = 'lesson_2';
    page['cursorScope'] = 'scanned_catalog_page';
    expect(
        AcademyCourseProgressCloud.parse(page,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNotNull);
    page['nextCursor'] = 'lesson_0';
    expect(
        AcademyCourseProgressCloud.parse(page,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNull);
  });
  test('reject answer keys in progress summaries', () {
    final leaked = valid();
    (leaked['lessons'] as List).first['choices'] = [1, 0];
    expect(
        AcademyCourseProgressCloud.parse(leaked,
            courseId: 'course_1', mode: 'student', cohortId: 'cohort_1'),
        isNull);
  });
}
