import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_lessons.dart';
import 'package:smart_horizons_academy/core/academy/academy_program_seed.dart';

/// Section 02 item 08 (الدروس): what a learner sees, the sector lookup, and level labels, checked by hand.
void main() {
  test(
      'the learner view hides teacher notes and replaces invalid values with safe defaults',
      () {
    final view = AcademyLessons.learnerView({
      'masteryPercent': 0,
      'linkedAssessmentId': '   ',
      'contentVersion': 0,
      'teacherInstructions': 'ملاحظات سرية للمعلم',
      'activities': ['نشاط', '   '],
    });
    expect(view.containsKey('teacherInstructions'), isFalse);
    expect(view['activities'], ['نشاط']);
    expect(view['masteryPercent'], isNull);
    expect(view['linkedAssessmentId'], isNull);
    expect(view['contentVersion'], 1);
  });

  test('a valid mastery mark and assessment reference are shown as stored', () {
    final view = AcademyLessons.learnerView({
      'masteryPercent': 100,
      'linkedAssessmentId': ' تقييم-1 ',
      'contentVersion': 3,
    });
    expect(view['masteryPercent'], 100);
    expect(view['linkedAssessmentId'], 'تقييم-1');
    expect(view['contentVersion'], 3);
  });

  test('a missing or unknown level has a label, and so does each known level',
      () {
    expect(AcademyLessons.levelLabel(null), 'غير محدد');
    expect(AcademyLessons.levelLabel(''), 'غير محدد');
    expect(AcademyLessons.levelLabel('advanced'), 'متقدم');
    expect(AcademyLessons.levelLabel('expert'), 'غير محدد');
  });

  test(
      'the sector of a sample lesson is its field; a cycle without a field has none',
      () {
    final byId = {
      for (final n in AcademyProgramSeed.nodes(now: DateTime.utc(2026, 11, 16)))
        n['id'].toString(): n,
    };
    expect(AcademyLessons.fieldOf('seed_program_basics_lesson_1', byId),
        'seed_field');

    final loop = {
      'a': {'id': 'a', 'type': 'lesson', 'parentId': 'b'},
      'b': {'id': 'b', 'type': 'unit', 'parentId': 'a'},
    };
    expect(AcademyLessons.fieldOf('a', loop), isNull);
  });
}
