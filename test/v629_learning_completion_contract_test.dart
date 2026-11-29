import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_learning_completion_cloud.dart';

void main() {
  const scope = AcademyLearningCompletionCloud.scope;
  const course = 'course_1', lesson = 'lesson_1';
  const cohort = 'cohort_1', student = 'student_01';
  final record = <String, dynamic>{
    'recordId': 'lc_example',
    'kind': 'lesson',
    'status': 'approved',
    'revision': 3,
    'courseId': course,
    'lessonId': lesson,
    'cohortId': cohort,
    'studentUid': student,
  };
  test('verified internal completion response can be parsed safely', () {
    final value = {'scope': scope, 'current': 'approved', 'record': record};
    expect(
        AcademyLearningCompletionCloud.parse(value,
            courseId: course,
            cohortId: cohort,
            studentUid: student,
            lessonId: lesson),
        isNotNull);
    expect(
        AcademyLearningCompletionCloud.parse(value,
            courseId: 'another',
            cohortId: cohort,
            studentUid: student,
            lessonId: lesson),
        isNull);
    expect(
        AcademyLearningCompletionCloud.parse(value,
            courseId: course,
            cohortId: cohort,
            studentUid: 'stranger',
            lessonId: lesson),
        isNull);
  });
  test(
      'no answer keys, official result or certificate can appear in the response',
      () {
    for (final field in [
      'correctIndex',
      'answerText',
      'choices',
      'officialGrade',
      'certificateId'
    ]) {
      final polluted = {...record, field: 1};
      expect(
          AcademyLearningCompletionCloud.parse(
              {'scope': scope, 'current': 'approved', 'record': polluted},
              courseId: course,
              cohortId: cohort,
              studentUid: student,
              lessonId: lesson),
          isNull);
    }
  });
  test(
      'course evidence must cover the entire bounded, unique published lesson set',
      () {
    final courseRecord = <String, dynamic>{
      'recordId': 'cc_sample',
      'kind': 'course',
      'status': 'approved',
      'revision': 1,
      'courseId': course,
      'lessonId': null,
      'studentUid': student,
      'cohortId': cohort,
    };
    final report = <String, dynamic>{
      'scope': scope,
      'status': 'approved',
      'record': courseRecord,
      'lessonCount': 1,
      'allApproved': true,
      'lessons': [
        {'lessonId': lesson, 'title': 'مقدمة', 'status': 'approved'}
      ],
    };
    expect(
        AcademyLearningCompletionCloud.parse(report,
            courseId: course, cohortId: cohort, studentUid: student),
        isNotNull);
    expect(
        AcademyLearningCompletionCloud.parse({...report, 'allApproved': false},
            courseId: course, cohortId: cohort, studentUid: student),
        isNull);
    expect(
        AcademyLearningCompletionCloud.parse({
          ...report,
          'lessons': [
            {'lessonId': lesson, 'title': 'مقدمة', 'status': 'approved'},
            {'lessonId': lesson, 'title': 'مكرر', 'status': 'approved'},
          ],
          'lessonCount': 2
        }, courseId: course, cohortId: cohort, studentUid: student),
        isNull);
  });
  test('unsigned completion status cannot be interpreted as approved', () {
    expect(
        AcademyLearningCompletionCloud.parse(
            {'scope': scope, 'current': 'approved', 'record': null},
            courseId: course,
            cohortId: cohort,
            studentUid: student,
            lessonId: lesson),
        isNull);
    expect(
        AcademyLearningCompletionCloud.parse(
            {'scope': scope, 'current': 'not_requested', 'record': null},
            courseId: course,
            cohortId: cohort,
            studentUid: student,
            lessonId: lesson),
        isNotNull);
  });
}
