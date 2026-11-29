import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_learning_activity_cloud.dart';

void main() {
  final metrics = <String, dynamic>{
    'publishedAssignments': 1,
    'submittedAssignments': 1,
    'returnedAssignments': 0,
    'reviewedAssignments': 0,
    'publishedQuizzes': 1,
    'attemptedQuizzes': 1,
    'totalPublishedActivities': 2,
    'participatedActivities': 2,
    'participationPercent': 100,
    'averageBestPracticePercent': 50,
  };
  final valid = <String, dynamic>{
    'lessonId': 'lesson_1',
    'courseId': 'course_1',
    'cohortId': 'cohort_1',
    'enrollmentVerified': true,
    'scope': AcademyLearningActivityCloud.scope,
    'metrics': metrics,
    'assignments': [
      {'id': 'hw_1', 'title': 'واجب', 'status': 'submitted', 'attempts': 1}
    ],
    'quizzes': [
      {
        'id': 'qz_1',
        'title': 'اختبار',
        'status': 'attempted',
        'attempts': 1,
        'bestPercentage': 50
      }
    ],
    'nextSteps': <Map<String, dynamic>>[],
  };
  test('verified formative snapshot parses, without official grading', () {
    final parsed = AcademyLearningActivityCloud.parse(valid,
        lessonId: 'lesson_1', cohortId: 'cohort_1');
    expect(parsed, isNotNull);
    expect(parsed!['metrics']['averageBestPracticePercent'], 50);
    expect(parsed.containsKey('officialGrade'), isFalse);
  });
  test('wrong student cohort or unverifiable response is rejected', () {
    expect(
        AcademyLearningActivityCloud.parse(valid,
            lessonId: 'lesson_1', cohortId: 'wrong'),
        isNull);
    expect(
        AcademyLearningActivityCloud.parse(
            {...valid, 'enrollmentVerified': false},
            lessonId: 'lesson_1', cohortId: 'cohort_1'),
        isNull);
    expect(
        AcademyLearningActivityCloud.parse(
            {...valid, 'scope': 'official_completion'},
            lessonId: 'lesson_1', cohortId: 'cohort_1'),
        isNull);
  });
  test('invalid counters and leaked answer keys are rejected', () {
    expect(
        AcademyLearningActivityCloud.parse({
          ...valid,
          'metrics': {...metrics, 'participatedActivities': 5}
        }, lessonId: 'lesson_1', cohortId: 'cohort_1'),
        isNull);
    expect(
        AcademyLearningActivityCloud.parse({
          ...valid,
          'quizzes': [
            {'id': 'qz_1', 'title': 'اختبار', 'correctIndex': 0}
          ]
        }, lessonId: 'lesson_1', cohortId: 'cohort_1'),
        isNull);
  });
}
