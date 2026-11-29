import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_learning_completion_cloud.dart';

void main() {
  const scope = AcademyLearningCompletionCloud.scope;
  const course = 'course_1', cohort = 'cohort_1', student = 'student_01';
  final record = <String, dynamic>{
    'recordId': 'cc_sample',
    'kind': 'course',
    'status': 'approved',
    'revision': 1,
    'courseId': course,
    'lessonId': null,
    'cohortId': cohort,
    'studentUid': student,
  };
  Map<String, dynamic>? parse(Map<String, dynamic> value) =>
      AcademyLearningCompletionCloud.parse(value,
          courseId: course, cohortId: cohort, studentUid: student);

  test(
      'large-course signed completion uses a server attestation, not 101 UI rows',
      () {
    expect(
        parse(<String, dynamic>{
          'scope': scope,
          'largeCourse': true,
          'status': 'approved',
          'record': record,
          'allApproved': true,
          'lessonCount': 101,
          'lessons': <Object>[]
        }),
        isNotNull);
  });
  test('unverified large course cannot be represented as approved', () {
    expect(
        parse(<String, dynamic>{
          'scope': scope,
          'largeCourse': true,
          'status': 'not_requested',
          'record': null,
          'allApproved': false,
          'lessonCount': null,
          'lessons': <Object>[]
        }),
        isNotNull);
    expect(
        parse(<String, dynamic>{
          'scope': scope,
          'largeCourse': true,
          'status': 'approved',
          'record': record,
          'allApproved': false,
          'lessonCount': null,
          'lessons': <Object>[]
        }),
        isNull);
    expect(
        parse(<String, dynamic>{
          'scope': scope,
          'largeCourse': true,
          'status': 'approved',
          'record': record,
          'allApproved': true,
          'lessonCount': 100,
          'lessons': <Object>[]
        }),
        isNull);
  });
  test(
      'large course cannot smuggle unofficial lesson list through batch response',
      () {
    expect(
        parse(<String, dynamic>{
          'scope': scope,
          'largeCourse': true,
          'status': 'approved',
          'record': record,
          'allApproved': true,
          'lessonCount': 101,
          'lessons': [
            {'lessonId': 'lesson_1'}
          ]
        }),
        isNull);
  });
}
