import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/weekly_plan_report.dart';

void main() {
  Map<String, dynamic> task(String id, String date, bool done, int minutes) => {
        'id': id,
        'nodeId': id,
        'title': id,
        'level': 5,
        'date': date,
        'minutes': minutes,
        'done': done,
      };

  test('counts planned work in the selected Monday-Sunday week', () {
    final rows = [
      task('a', '2026-11-09', true, 30),
      task('b', '2026-11-10', false, 45),
      task('c', '2026-11-15', false, 20),
      task('d', '2026-11-16', true, 60),
    ];
    final report = WeeklyPlanReport.calculate(rows,
        today: DateTime(2026, 11, 13), weekOf: DateTime(2026, 11, 13));
    expect(report['start'], '2026-11-09');
    expect(report['total'], 3);
    expect(report['completed'], 1);
    expect(report['due'], 2);
    expect(report['dueCompleted'], 1);
    expect(report['overdue'], 1);
    expect(report['plannedMinutes'], 95);
    expect(report['completedMinutes'], 30);
    expect(report['adherencePercent'], 50);
    expect(report['completionPercent'], 33);
    expect((report['days'] as List).length, 7);
  });

  test('empty week and no due tasks are safe', () {
    final report =
        WeeklyPlanReport.calculate([], today: DateTime(2026, 11, 13));
    expect(report['total'], 0);
    expect(report['adherencePercent'], 0);
  });

  test('invalid plan records are rejected', () {
    expect(() => WeeklyPlanReport.calculate([task('a', 'invalid', false, 30)]),
        throwsFormatException);
  });
}
