import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_lessons.dart';

void main() {
  test('the learner view never includes teacher instructions', () {
    final view = AcademyLessons.learnerView({
      'teacherInstructions': 'سر المعلم',
      'activities': ['تمرين'],
      'masteryPercent': 80,
      'linkedAssessmentId': ' quiz-1 ',
      'contentVersion': 4,
    });
    expect(view.containsKey('teacherInstructions'), isFalse);
    expect(view.values.any((v) => '$v'.contains('سر المعلم')), isFalse);
    expect(view['activities'], ['تمرين']);
    expect(view['masteryPercent'], 80);
    expect(view['linkedAssessmentId'], 'quiz-1');
    expect(view['contentVersion'], 4);
  });

  test('invalid or missing learner fields fall back to safe values', () {
    final view = AcademyLessons.learnerView({
      'masteryPercent': 150,
      'linkedAssessmentId': '  ',
      'activities': 'نص'
    });
    expect(view['masteryPercent'], isNull);
    expect(view['linkedAssessmentId'], isNull);
    expect(view['activities'], isEmpty);
    expect(view['contentVersion'], 1);
  });
}
