import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking.dart';

/// Section 01 item 03 (متابعة التقدم): boundary values checked by hand.
void main() {
  test(
      'stored lesson share accepts 50 and 100, and falls back to 80 outside the rule',
      () {
    expect(
        ProgressTracking.lessonSharePercent([
          {'lessonPercent': 100}
        ]),
        100);
    expect(
        ProgressTracking.lessonSharePercent([
          {'lessonPercent': 50}
        ]),
        50);
    expect(
        ProgressTracking.lessonSharePercent([
          {'lessonPercent': 110}
        ]),
        80);
    expect(
        ProgressTracking.lessonSharePercent([
          {'lessonPercent': '60'}
        ]),
        80);
    expect(ProgressTracking.setLessonSharePercent(100), [
      {'lessonPercent': 100}
    ]);
    expect(() => ProgressTracking.setLessonSharePercent(75),
        throwsFormatException);
  });

  test('a stored completion rule with an invalid minimum falls back to 90', () {
    expect(
        ProgressTracking.completionRule([
          {'requirePosition': 'yes', 'minPosition': 75}
        ]),
        {'requirePosition': false, 'minPosition': 90});
    expect(
        ProgressTracking.completionRule([
          {'requirePosition': true, 'minPosition': 45}
        ]),
        {'requirePosition': true, 'minPosition': 90});
    expect(
        ProgressTracking.setCompletionRule(
            requirePosition: false, minPosition: 100),
        [
          {'requirePosition': false, 'minPosition': 100}
        ]);
  });

  test('position rule is met exactly at the minimum and not one point below',
      () {
    expect(
        ProgressTracking.isComplete({'status': 2, 'positionAtCompletion': 90},
            requirePosition: true, minPosition: 90),
        isTrue);
    expect(
        ProgressTracking.isComplete({'status': 2, 'positionAtCompletion': 89},
            requirePosition: true, minPosition: 90),
        isFalse);
    expect(ProgressTracking.isComplete(null), isFalse);
  });

  test(
      'a position can only be saved for a lesson in progress and within 0 to 100',
      () {
    expect(
        () => LessonProgress.setPosition([
              {'id': 'a', 'status': 0}
            ], 'a', 50),
        throwsFormatException);
    expect(
        () => LessonProgress.setPosition([
              {'id': 'a', 'status': 1}
            ], 'a', 101),
        throwsFormatException);
    expect(
        LessonProgress.setPosition([
          {'id': 'a', 'status': 1}
        ], 'a', 60),
        [
          {'id': 'a', 'status': 1, 'position': 60}
        ]);
  });
}
