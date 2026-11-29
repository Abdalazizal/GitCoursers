import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_queue.dart';

void main() {
  final now = DateTime(2026, 11, 19);
  Map<String, dynamic> task(String id, String date,
          {String? priority, bool done = false}) =>
      <String, dynamic>{
        'id': id,
        'title': id,
        'date': date,
        'priority': priority,
        'done': done,
      };

  test('counts dashboard task states without mutating source', () {
    final rows = [
      task('late', '2026-11-18'),
      task('today', '2026-11-19'),
      task('next', '2026-11-20'),
      task('bad', '2026-02-30'),
      task('done', '2026-11-18', done: true)
    ];
    final copy = rows.map((e) => {...e}).toList();
    expect(StudentDashboardQueue.counts(rows, now), {
      'overdue': 1,
      'today': 1,
      'upcoming': 1,
      'invalid': 1,
      'done': 1,
    });
    expect(rows, copy);
  });

  test('filters priority and supports legacy records without priority', () {
    final rows = [
      task('urgent', '2026-11-19', priority: 'urgent'),
      task('legacy', '2026-11-19'),
      task('high', '2026-11-19', priority: 'high')
    ];
    expect(
        StudentDashboardQueue.select(rows, now: now, priority: 'urgent')
            .map((e) => e['id']),
        ['urgent']);
    expect(
        StudentDashboardQueue.select(rows, now: now, priority: 'normal')
            .map((e) => e['id']),
        ['legacy']);
  });

  test('orders by title, date and priority with stable source records', () {
    final rows = [
      task('z', '2026-11-21', priority: 'low'),
      task('a', '2026-11-22', priority: 'urgent'),
      task('b', '2026-11-19', priority: 'high')
    ];
    final original = rows.map((e) => {...e}).toList();
    expect(
        StudentDashboardQueue.select(rows, now: now, order: 'title')
            .map((e) => e['id']),
        ['a', 'b', 'z']);
    expect(
        StudentDashboardQueue.select(rows, now: now, order: 'date')
            .map((e) => e['id']),
        ['b', 'z', 'a']);
    expect(
        StudentDashboardQueue.select(rows, now: now, order: 'priority')
            .map((e) => e['id']),
        ['a', 'b', 'z']);
    expect(rows, original);
  });

  test('pagination never exceeds available tasks', () {
    final rows = List.generate(25, (i) => task('$i', '2026-11-19'));
    expect(StudentDashboardQueue.select(rows, now: now).length, 12);
    expect(StudentDashboardQueue.select(rows, now: now, limit: 24).length, 24);
    expect(StudentDashboardQueue.select(rows, now: now, limit: 36).length, 25);
  });
}
