import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_brief.dart';

void main() {
  final now = DateTime(2026, 11, 19, 12);
  Map<String, dynamic> task(String id, String date,
          {bool done = false, String priority = 'normal', int minutes = 30}) =>
      {
        'id': id,
        'date': date,
        'done': done,
        'priority': priority,
        'minutes': minutes,
      };

  test('counts overdue, today and next seven days without modifying input', () {
    final rows = [
      task('a', '2026-11-18', priority: 'urgent'),
      task('b', '2026-11-19'),
      task('c', '2026-11-26', priority: 'high'),
      task('d', '2026-11-27'),
      task('e', '2026-11-17', done: true),
    ];
    final snapshot = rows.map((e) => Map<String, dynamic>.from(e)).toList();
    final result = StudentDashboardBrief.calculate(rows, now: now);
    expect(result['overdue'], 1);
    expect(result['dueToday'], 1);
    expect(result['nextSevenDays'], 1);
    expect(result['completed'], 1);
    expect(result['urgent'], 2);
    expect(rows, snapshot);
  });

  test('invalid dates are reported, not treated as overdue', () {
    final result = StudentDashboardBrief.calculate([
      task('bad', '2026-02-30'),
      task('empty', ''),
    ], now: now);
    expect(result['invalidDates'], 2);
    expect(result['overdue'], 0);
    expect(StudentDashboardBrief.recommendation(result),
        contains('تاريخًا صالحًا'));
  });

  test('duration seconds take precedence over rounded minutes', () {
    final result = StudentDashboardBrief.calculate([
      {...task('a', '2026-11-19'), 'durationSeconds': 75},
      task('b', '2026-11-19', minutes: 2),
    ], now: now);
    expect(result['remainingSeconds'], 195);
  });

  test('recommendation prioritizes overdue tasks', () {
    final result = StudentDashboardBrief.calculate([
      task('a', '2026-11-18'),
      task('b', '2026-11-19'),
    ], now: now);
    expect(StudentDashboardBrief.recommendation(result), contains('المتأخرة'));
  });
}
