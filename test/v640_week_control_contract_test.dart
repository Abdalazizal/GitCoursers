import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/academy/academy_week_control_screen.dart';

void main() {
  test('institutional weekly planner retains its course identity', () {
    const screen = AcademyWeekControlScreen(
        courseId: 'course_1', courseTitle: 'المهارات الرقمية');
    expect(screen.courseId, 'course_1');
    expect(screen.courseTitle, 'المهارات الرقمية');
  });
}
