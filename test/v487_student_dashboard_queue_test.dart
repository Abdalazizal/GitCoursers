import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_queue.dart';

void main() {
  final now = DateTime(2026, 11, 19, 14);
  Map<String, dynamic> task(String id, String date,
          {String priority = 'normal', bool done = false, String notes = ''}) =>
      {
        'id': id,
        'title': id,
        'date': date,
        'priority': priority,
        'done': done,
        'notes': notes,
      };

  test('prioritizes overdue and urgent without changing stored records', () {
    final rows = [
      task('future', '2026-11-20'),
      task('late', '2026-11-18'),
      task('urgent', '2026-11-18', priority: 'urgent')
    ];
    final snapshot = rows.map((e) => {...e}).toList();
    final result = StudentDashboardQueue.select(rows, now: now);
    expect(result.map((e) => e['id']), ['urgent', 'late', 'future']);
    expect(rows, snapshot);
  });

  test('searches notes and excludes completed or invalid dates', () {
    final rows = [
      task('a', '2026-11-19', notes: 'رياضيات'),
      task('b', '2026-11-19', done: true, notes: 'رياضيات'),
      task('c', '2026-02-30', notes: 'رياضيات')
    ];
    expect(
        StudentDashboardQueue.select(rows, now: now, search: 'رياضيات').length,
        1);
  });

  test('supports today, overdue, week and all scopes', () {
    final rows = [
      task('past', '2026-11-18'),
      task('today', '2026-11-19'),
      task('week', '2026-11-26'),
      task('later', '2026-12-01')
    ];
    expect(
        StudentDashboardQueue.select(rows, now: now, scope: 'today').length, 1);
    expect(
        StudentDashboardQueue.select(rows, now: now, scope: 'overdue').length,
        1);
    expect(
        StudentDashboardQueue.select(rows, now: now, scope: 'week').length, 2);
    expect(
        StudentDashboardQueue.select(rows, now: now, scope: 'all').length, 4);
  });

  test('enforces display limit and does not mutate the input', () {
    final rows = List.generate(30, (i) => task('$i', '2026-11-19'));
    expect(StudentDashboardQueue.select(rows, now: now).length, 12);
    expect(StudentDashboardQueue.select(rows, now: now, limit: 3).length, 3);
    expect(rows.length, 30);
  });
}
