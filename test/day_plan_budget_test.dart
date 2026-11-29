import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_settings.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_budget.dart';

void main() {
  test(
      'evaluates planned minutes, budget overrun, task cap, and Pomodoro blocks',
      () {
    // 50 min session with 25 min focus = 2 blocks, 1 break of 5. 30 min = 2 blocks, 1 break of 5.
    final result = DayPlanBudget.evaluate(
        agenda: [
          {'durationMinutes': 50},
          {'durationMinutes': 30},
        ],
        taskCount: 12,
        budgetMinutes: 60,
        maxTasks: 10,
        focusMinutes: 25,
        breakMinutes: 5);
    expect(result['plannedMinutes'], 80);
    expect(result['overBudgetMinutes'], 20);
    expect(result['overCap'], isTrue);
    expect(result['focusBlocks'], 4);
    expect(result['breakMinutes'], 10);
  });

  test('no overrun and no cap breach when within limits', () {
    final result = DayPlanBudget.evaluate(
        agenda: [
          {'durationMinutes': 25}
        ],
        taskCount: 3,
        budgetMinutes: 60,
        maxTasks: 10,
        focusMinutes: 25,
        breakMinutes: 5);
    expect(result['overBudgetMinutes'], 0);
    expect(result['overCap'], isFalse);
    expect(result['focusBlocks'], 1);
    expect(result['breakMinutes'], 0);
  });

  test('a session without a valid duration is ignored', () {
    final result = DayPlanBudget.evaluate(
        agenda: [
          {'durationMinutes': 0},
          {'durationMinutes': 'x'},
          {}
        ],
        taskCount: 0,
        budgetMinutes: 60,
        maxTasks: 10,
        focusMinutes: 25,
        breakMinutes: 5);
    expect(result['plannedMinutes'], 0);
    expect(result['focusBlocks'], 0);
  });

  test(
      'dashboard settings clamp the day-plan values and keep defaults for missing ones',
      () {
    final defaults = DashboardSettings.fromRecords(const []);
    expect(defaults.dayBudgetMinutes, 180);
    expect(defaults.maxTasksPerDay, 10);
    expect(defaults.focusMinutes, 25);
    expect(defaults.breakMinutes, 5);

    // V4.45 exact-duration bounds: budget 1..720 min, focus 1..60, break 1..30.
    final clamped = DashboardSettings.fromRecords([
      {
        'dayBudgetMinutes': 0,
        'maxTasksPerDay': 0,
        'focusMinutes': 100,
        'breakMinutes': 99
      },
    ]);
    expect(clamped.dayBudgetMinutes, 1);
    expect(clamped.maxTasksPerDay, 1);
    expect(clamped.focusMinutes, 60);
    expect(clamped.breakMinutes, 30);
    final low = DashboardSettings.fromRecords([
      {'dayBudgetMinutes': 5, 'focusMinutes': 1, 'breakMinutes': 1},
    ]);
    expect(low.dayBudgetMinutes, 5);
    expect(low.focusMinutes, 1);
    expect(low.breakMinutes, 1);

    final high = DashboardSettings.fromRecords([
      {'dayBudgetMinutes': 9999, 'maxTasksPerDay': 999}
    ]);
    expect(high.dayBudgetMinutes, 720);
    expect(high.maxTasksPerDay, 50);
  });
}
