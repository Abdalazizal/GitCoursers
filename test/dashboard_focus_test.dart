import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/dashboard_focus.dart';

void main() {
  final today = DateTime(2026, 11, 13);
  final tasks = <Map<String, dynamic>>[
    {'id': 'old', 'date': '2026-11-12', 'done': false},
    {'id': 'today', 'date': '2026-11-13', 'done': false},
    {'id': 'future', 'date': '2026-11-14', 'done': false},
    {'id': 'done', 'date': '2026-11-11', 'done': true},
    {'id': 'invalid', 'date': '2026-02-31', 'done': false},
  ];
  test('today shows only unfinished tasks due today', () {
    expect(DashboardFocus.dueToday(tasks, now: today).map((e) => e['id']),
        ['today']);
  });
  test('overdue ignores completed and invalid dates', () {
    expect(
        DashboardFocus.overdue(tasks, now: today).map((e) => e['id']), ['old']);
  });
  test('limit and weekly total', () {
    expect(DashboardFocus.overdue(tasks, now: today, limit: 0), isEmpty);
    expect(DashboardFocus.weeklyTotal([1, 0, 2, 0, 1, 0, 0]), 4);
  });
}
