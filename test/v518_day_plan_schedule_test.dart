import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_schedule.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';

Map<String, dynamic> task(String id, String date,
        {String? time, int seconds = 1800}) =>
    {
      'id': id,
      'nodeId': 'manual:$id',
      'title': id,
      'date': date,
      'minutes': (seconds + 59) ~/ 60,
      'durationSeconds': seconds,
      'done': false,
      if (time != null) 'startAt': time,
    };

void main() {
  test('minute precision and local timestamp round trip', () {
    final d = DateTime(2026, 11, 19, 14, 37);
    final row = task('a', '2026-11-19', time: DayPlanSchedule.encode(d));
    expect(DayPlanSchedule.start(row), d);
    expect(StudyPlan.validate([row]), isEmpty);
  });
  test('date-only legacy records remain valid', () {
    expect(StudyPlan.validate([task('a', '2026-11-19')]), isEmpty);
  });
  test('invalid or mismatched date and time is rejected', () {
    expect(
        StudyPlan.validate(
            [task('a', '2026-11-19', time: '2026-11-20T12:30:00')]),
        isNotEmpty);
    expect(
        StudyPlan.validate(
            [task('a', '2026-11-19', time: '2026-11-19T25:30:00')]),
        isNotEmpty);
  });
  test('overlapping unfinished tasks are detected, adjacent tasks are not', () {
    final a = task('a', '2026-11-19', time: '2026-11-19T10:00:00');
    final b = task('b', '2026-11-19', time: '2026-11-19T10:15:00');
    final c = task('c', '2026-11-19', time: '2026-11-19T10:30:00');
    expect(DayPlanSchedule.conflicts([a, b]), hasLength(1));
    expect(DayPlanSchedule.conflicts([a, c]), isEmpty);
    b['done'] = true;
    expect(DayPlanSchedule.conflicts([a, b]), isEmpty);
  });
}
