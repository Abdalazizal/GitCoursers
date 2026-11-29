import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_training_cloud.dart';

void main() {
  test('practice IDs are unique and URL-safe', () {
    final ids = List.generate(120, (_) => AcademyTrainingCloud.newId());
    expect(ids.toSet().length, 120);
    expect(ids.every(AcademyTrainingCloud.validId), isTrue);
    expect(AcademyTrainingCloud.validId('bad-value'), isFalse);
  });
  test('dates reject calendar overflow and incomplete assignment', () {
    expect(AcademyTrainingCloud.validDate('2026-02-30'), isFalse);
    expect(AcademyTrainingCloud.validDate('2028-02-29'), isTrue);
    expect(AcademyTrainingCloud.validDate(''), isTrue);
    expect(
        AcademyTrainingCloud.validAssignment(
            title: 'حصة',
            instructions: 'التعليمات التدريبية المفصلة',
            dueOn: '2026-11-20',
            maxAttempts: 2),
        isTrue);
    expect(
        AcademyTrainingCloud.validAssignment(
            title: 'س',
            instructions: 'قصير',
            dueOn: '2026-02-30',
            maxAttempts: 5),
        isFalse);
  });
  test('student views only published non-duplicated tasks for own lesson', () {
    final one = AcademyTrainingCloud.newId(),
        two = AcademyTrainingCloud.newId();
    final rows = [
      {
        'assignmentId': one,
        'lessonId': 'lesson_1',
        'title': 'تدريب',
        'instructions': 'حل تدريبي',
        'status': 'published',
        'revision': 3,
        'maxAttempts': 2
      },
      {
        'assignmentId': one,
        'lessonId': 'lesson_1',
        'title': 'تدريب',
        'instructions': 'حل تدريبي',
        'status': 'published',
        'revision': 3,
        'maxAttempts': 2
      },
      {
        'assignmentId': two,
        'lessonId': 'lesson_1',
        'title': 'سرّي',
        'instructions': 'غير منشور',
        'status': 'draft',
        'revision': 1,
        'maxAttempts': 2
      },
      {
        'assignmentId': AcademyTrainingCloud.newId(),
        'lessonId': 'lesson_2',
        'title': 'خطأ',
        'instructions': 'خارج الدرس',
        'status': 'published',
        'revision': 3,
        'maxAttempts': 2
      },
    ];
    expect(
        AcademyTrainingCloud.assignments(rows,
                lessonId: 'lesson_1', staff: false)
            .length,
        1);
    expect(
        AcademyTrainingCloud.assignments(rows,
                lessonId: 'lesson_1', staff: true)
            .length,
        2);
  });
}
