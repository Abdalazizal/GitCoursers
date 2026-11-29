import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_budget.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/lesson_review_plan.dart';

void main() {
  test('Pomodoro splits exact seconds, without rounding up each block', () {
    final result = DayPlanBudget.evaluate(
      agenda: [
        {'durationMinutes': 3, 'durationSeconds': 121}
      ],
      taskCount: 1,
      budgetMinutes: 2,
      maxTasks: 10,
      focusMinutes: 1,
      breakMinutes: 1,
      budgetSeconds: 120,
      focusSeconds: 61,
      breakSeconds: 13,
    );
    expect(result['plannedSeconds'], 121);
    expect(result['overBudgetSeconds'], 1);
    expect(result['focusBlocks'], 2);
    expect(result['breakSeconds'], 13);
  });
  test('Legacy minute-only agenda remains readable', () {
    final result = DayPlanBudget.evaluate(
      agenda: [
        {'durationMinutes': 2}
      ],
      taskCount: 1,
      budgetMinutes: 3,
      maxTasks: 5,
      focusMinutes: 1,
      breakMinutes: 1,
    );
    expect(result['plannedSeconds'], 120);
    expect(result['focusBlocks'], 2);
  });
  test('Review plan accepts a 17-second task and preserves exact duration', () {
    final rows = LessonReviewPlan.merge(
      existing: [],
      recommendations: [
        {'nodeId': 'n1', 'title': 'درس', 'missedCount': 1},
      ],
      start: DateTime(2026, 11, 18),
      dailySeconds: 60,
      secondsPerTask: 17,
    );
    expect(rows.single['durationSeconds'], 17);
    expect(rows.single['minutes'], 1);
    expect(StudyPlan.validate(rows), isEmpty);
  });
}
