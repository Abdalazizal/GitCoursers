import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/weekly_plan_report.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';
import 'package:smart_horizons_academy/core/learning/plan_calendar_bridge.dart';

void main() {
  test('normalization preserves seconds and derives legacy minutes', () {
    final value = StudyDuration.normalized({'durationSeconds': 75});
    expect(value['durationSeconds'], 75);
    expect(value['minutes'], 2);
    expect(StudyDuration.seconds({'minutes': 2}), 120);
  });
  test('weekly totals round once, not once per task', () {
    final monday = DateTime(2026, 11, 16);
    final tasks = [
      for (var i = 0; i < 2; i++)
        {
          'id': 'task$i',
          'nodeId': 'lesson$i',
          'title': 'درس',
          'date': '2026-11-16',
          'minutes': 1,
          'durationSeconds': 35,
          'done': true,
        }
    ];
    expect(StudyPlan.validate(tasks), isEmpty);
    final report =
        WeeklyPlanReport.calculate(tasks, today: monday, weekOf: monday);
    expect(report['plannedSeconds'], 70);
    expect(report['plannedMinutes'], 2);
    expect(report['completedSeconds'], 70);
    expect(StudyPlan.summary(tasks)['minutes'], 2);
  });
  test('calendar bridge retains a sub-minute task', () {
    final tasks = [
      {
        'id': 'a',
        'nodeId': 'lesson',
        'title': 'قصير',
        'date': '2026-11-16',
        'minutes': 1,
        'durationSeconds': 15,
        'done': false,
      }
    ];
    final sessions = PlanCalendarBridge.merge([], tasks);
    expect(sessions.single['durationSeconds'], 15);
    expect(StudyPlanner.validSession(sessions.single), isTrue);
  });
  test('reminder lead time accepts exact seconds', () {
    final start = DateTime(2026, 11, 16, 12);
    final session = {
      'title': 'جلسة',
      'startsAt': start.toIso8601String(),
      'durationMinutes': 1,
      'durationSeconds': 30,
      'priority': 'normal',
      'done': false,
    };
    expect(
        StudyPlanner.reminders(
            [session], start.subtract(const Duration(seconds: 20)),
            secondsBefore: 15),
        isEmpty);
    expect(
        StudyPlanner.reminders(
            [session], start.subtract(const Duration(seconds: 10)),
            secondsBefore: 15),
        hasLength(1));
  });
}
