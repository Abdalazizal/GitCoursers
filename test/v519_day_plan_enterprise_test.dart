import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_schedule.dart';
import 'package:smart_horizons_academy/core/learning/plan_calendar_bridge.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_enterprise_report.dart';

Map<String, dynamic> task(String id, String time, {int seconds = 900}) => {
      'id': id,
      'nodeId': 'lesson:$id',
      'title': id,
      'date': '2026-11-19',
      'startAt': time,
      'minutes': (seconds + 59) ~/ 60,
      'durationSeconds': seconds,
      'done': false,
    };

void main() {
  test('calendar import retains user-selected hour and minute', () {
    final rows =
        PlanCalendarBridge.merge([], [task('a', '2026-11-19T09:47:00')]);
    expect(DateTime.parse(rows.single['startsAt'] as String).hour, 9);
    expect(DateTime.parse(rows.single['startsAt'] as String).minute, 47);
    expect(PlanCalendarBridge.merge(rows, [task('a', '2026-11-19T09:47:00')]),
        hasLength(1));
  });
  test('agenda sorts by time and does not invent an hour', () {
    final tasks = [
      task('b', '2026-11-19T12:00:00'),
      task('a', '2026-11-19T09:00:00'),
      {'id': 'untimed', 'date': '2026-11-19', 'minutes': 30, 'done': false}
    ];
    expect(
        DayPlanSchedule.agenda(tasks, DateTime(2026, 11, 19))
            .map((r) => r['id']),
        ['a', 'b']);
    expect(
        DayPlanSchedule.dayMetrics(tasks, DateTime(2026, 11, 19))['scheduled'],
        2);
  });
  test('detailed overlap is exact in seconds', () {
    final rows = [
      task('a', '2026-11-19T10:00:00', seconds: 901),
      task('b', '2026-11-19T10:15:00', seconds: 300)
    ];
    expect(DayPlanSchedule.conflictDetails(rows).single['overlapSeconds'], 1);
  });
  test('CSV preserves seconds and neutralizes spreadsheet formulas', () {
    final rows = [task('a', '2026-11-19T10:00:00')..['title'] = '=1+1'];
    final csv = DayPlanEnterpriseReport.csv(rows, DateTime(2026, 11, 19));
    expect(csv, contains("'=1+1"));
    expect(csv, contains('900'));
    expect(csv, startsWith('\uFEFF'));
  });
  test('ten thousand tasks are counted without fabricated appointments', () {
    final rows = List.generate(
        10000,
        (i) => {
              'id': '$i',
              'title': 'task$i',
              'date': '2026-11-19',
              'minutes': 1,
              'done': i.isEven,
            });
    final watch = Stopwatch()..start();
    final metrics = DayPlanSchedule.dayMetrics(rows, DateTime(2026, 11, 19));
    watch.stop();
    expect(metrics['total'], 10000);
    expect(metrics['done'], 5000);
    expect(metrics['scheduled'], 0);
    // Diagnostic only: machine-dependent timing is not a pass/fail threshold.
    // ignore: avoid_print
    print('day-plan 10000 task metrics: ${watch.elapsedMilliseconds} ms');
  });
}
