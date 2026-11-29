import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/plan_session_sync.dart';
import 'package:smart_horizons_academy/core/learning/plan_calendar_bridge.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_enterprise_report.dart';

Map<String, dynamic> task(String time) => {
      'id': 'a',
      'nodeId': 'lesson:a',
      'title': 'درس',
      'date': '2026-11-19',
      'startAt': time,
      'minutes': 30,
      'durationSeconds': 1800,
      'done': false,
    };

void main() {
  test('changing clock time updates a still-linked imported session', () {
    final old = task('2026-11-19T09:10:00');
    final updated = task('2026-11-19T11:45:00');
    final sessions = PlanCalendarBridge.merge([], [old]);
    final result =
        PlanSessionSync.reflectPlanChanges([old], [updated], sessions);
    expect(DateTime.parse(result.single['startsAt'] as String).hour, 11);
    expect(DateTime.parse(result.single['startsAt'] as String).minute, 45);
  });
  test('manual calendar override is preserved when plan time changes', () {
    final old = task('2026-11-19T09:10:00');
    final updated = task('2026-11-19T11:45:00');
    final sessions = PlanCalendarBridge.merge([], [old]);
    sessions.single['startsAt'] = '2026-11-19T13:22:00';
    final result =
        PlanSessionSync.reflectPlanChanges([old], [updated], sessions);
    expect(result.single['startsAt'], '2026-11-19T13:22:00');
  });
  test('day report includes saved appointment and exact duration', () {
    final csv = DayPlanEnterpriseReport.csv(
        [task('2026-11-19T11:45:00')], DateTime(2026, 11, 19));
    expect(csv, contains('11:45:00'));
    expect(csv, contains('1800'));
  });
}
