import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_lesson_cloud.dart';

void main() {
  final published = <String, dynamic>{
    'institutionId': 'school_01',
    'recordId': 'lesson_1',
    'type': 'lesson',
    'status': 'published',
    'parentId': 'course_1',
    'title': 'مقدمة في البرمجة',
    'unitId': 'unit_1',
    'sequence': 1,
    'durationSeconds': 61,
    'description': 'تعريف بالمبادئ',
    'prerequisites': <String>[],
    'contentBlocks': [
      {'kind': 'text', 'title': 'شرح', 'body': 'ما هو المتغير؟'},
      {'kind': 'video', 'title': 'تمهيد', 'url': 'https://example.org/intro'},
    ],
  };

  test('content blocks and prerequisite ids parse safely and roundtrip', () {
    final text = AcademyLessonCloud.blocksText(published['contentBlocks']);
    expect(AcademyLessonCloud.parseBlocks(text), published['contentBlocks']);
    expect(AcademyLessonCloud.parsePrerequisites('lesson_1، lesson_2'),
        ['lesson_1', 'lesson_2']);
    expect(AcademyLessonCloud.parseBlocks(' '), isEmpty);
  });

  test('unsafe external links and malformed materials are refused locally', () {
    for (final bad in [
      'file | مصدر | http://example.org/file',
      'video | محلي | https://localhost/watch',
      'link | محلي | https://192.168.1.3',
      'link | خبيث | javascript:alert(1)',
      'text | شرح | ',
      'text | شرح | أ\n',
      'other | عنوان | محتوى',
    ]) {
      expect(() => AcademyLessonCloud.parseBlocks(bad), throwsFormatException,
          reason: bad);
    }
    expect(() => AcademyLessonCloud.parsePrerequisites('lesson_a،lesson_a'),
        throwsFormatException);
    expect(() => AcademyLessonCloud.parsePrerequisites('../other'),
        throwsFormatException);
  });

  test(
      'only published lessons from the selected institution and unit are shown',
      () {
    Map<String, dynamic>? parse(Map<String, dynamic> row) =>
        AcademyLessonCloud.publishedLesson(row,
            courseId: 'course_1',
            unitIds: {'unit_1'},
            institutionId: 'school_01');
    final row = parse(published);
    expect(row?['durationSeconds'], 61);
    expect((row?['blocks'] as List).length, 2);
    expect(parse({...published, 'status': 'draft'}), isNull);
    expect(parse({...published, 'parentId': 'other'}), isNull);
    expect(parse({...published, 'institutionId': 'other'}), isNull);
    expect(parse({...published, 'unitId': 'unknown'}), isNull);
    expect(parse({...published, 'sequence': 0}), isNull);
    expect(
        parse({
          ...published,
          'contentBlocks': [
            {'kind': 'link', 'title': 'غير آمن', 'url': 'http://example.org'},
          ]
        }),
        isNull);
  });
}
