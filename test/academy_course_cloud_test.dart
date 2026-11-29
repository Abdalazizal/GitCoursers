import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course_cloud.dart';

void main() {
  final course = <String, dynamic>{
    'institutionId': 'school_01',
    'recordId': 'course_web',
    'type': 'course',
    'status': 'published',
    'parentId': 'program_1',
    'title': 'تطوير الويب',
    'description': 'تعلم بناء صفحات الويب',
    'courseCode': 'WEB-101',
    'level': 'beginner',
    'deliveryMode': 'self_paced',
    'completionPercent': 80,
    'learningOutcomes': ['بناء صفحات سليمة'],
    'instructors': ['د. أمل'],
    'entryRequirements': 'أساسيات الحاسوب',
    'outline': [
      {
        'id': 'u1',
        'title': 'HTML',
        'outcome': 'صفحة سليمة',
        'durationSeconds': 3601
      },
      {
        'id': 'u2',
        'title': 'CSS',
        'outcome': 'تصميم متجاوب',
        'durationSeconds': 62
      },
    ],
    'plannedSeconds': 3663,
  };

  test('course outline parsing preserves exact seconds and printable roundtrip',
      () {
    final text = AcademyCourseCloud.outlineText(course['outline']);
    expect(AcademyCourseCloud.parseOutline(text), course['outline']);
    expect(AcademyCourseCloud.exactDuration(3663), '01:01:03');
    expect(AcademyCourseCloud.exactDuration(1), '00:00:01');
    expect(AcademyCourseCloud.parseOutline('   '), isEmpty);
  });

  test('malformed, duplicate, or fractional unit seconds are rejected', () {
    for (final bad in [
      'unit | title | outcome | 0',
      'unit | title | outcome | 1.5',
      'unit | title | outcome | 86401',
      'unit | title | outcome | 5\nunit | repeat | outcome | 6',
      '../id | title | outcome | 5',
      'unit | title | outcome',
      'unit | title | outcome | 5\n',
    ]) {
      expect(() => AcademyCourseCloud.parseOutline(bad), throwsFormatException,
          reason: bad);
    }
  });

  test('expanded unit controls preserve 100 stable IDs and exact seconds', () {
    final outline = List<Map<String, dynamic>>.generate(
        100,
        (i) => {
              'id': 'unit_$i',
              'title': 'عنوان $i',
              'outcome': 'مخرج $i',
              'durationSeconds': i + 1,
            });
    final serialized = AcademyCourseCloud.outlineText(outline);
    expect(AcademyCourseCloud.parseOutline(serialized), outline);
    expect(
        AcademyCourseCloud.publishedCourse({
          ...course,
          'outline': outline,
          'plannedSeconds': 5050,
        }, programId: 'program_1'),
        isNotNull);
    expect(
        () => AcademyCourseCloud.parseOutline(
            '$serialized\nunit_100 | زائد | زائد | 1'),
        throwsFormatException);
  });

  test('published course requires matching program and authoritative shape',
      () {
    final parsed = AcademyCourseCloud.publishedCourse(course,
        programId: 'program_1', institutionId: 'school_01');
    expect(parsed?['seconds'], 3663);
    expect((parsed?['outline'] as List).length, 2);
    expect(AcademyCourseCloud.publishedCourse(course, programId: 'program_2'),
        isNull);
    expect(
        AcademyCourseCloud.publishedCourse(course,
            programId: 'program_1', institutionId: 'other'),
        isNull);
    expect(
        AcademyCourseCloud.publishedCourse({...course, 'status': 'draft'},
            programId: 'program_1'),
        isNull);
    expect(
        AcademyCourseCloud.publishedCourse({...course, 'plannedSeconds': 3660},
            programId: 'program_1'),
        isNull);
    expect(
        AcademyCourseCloud.publishedCourse({
          ...course,
          'outline': [
            course['outline'][0],
            course['outline'][0],
          ]
        }, programId: 'program_1'),
        isNull);
    expect(
        AcademyCourseCloud.publishedCourse(
            {...course, 'completionPercent': '80'},
            programId: 'program_1'),
        isNull);
  });
}
