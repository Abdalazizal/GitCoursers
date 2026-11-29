import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/dashboard_activity.dart';
import 'package:smart_horizons_academy/core/learning/recent_activity.dart';

void main() {
  // 2026-11-16 is a Monday. This week: Mon 16 to Sun 22. Previous week: Mon 9 to Sun 15.
  final now = DateTime(2026, 11, 16, 12);

  test('completionsInWeek counts only completions inside the requested week',
      () {
    final plan = [
      {'done': true, 'completedAt': '2026-11-16T09:00:00'},
      {'done': true, 'completedAt': '2026-11-15T10:00:00'},
      {'done': true, 'completedAt': '2026-11-09T08:00:00'},
      {'done': true, 'completedAt': '2026-11-08T23:00:00'},
      {'done': true, 'completedAt': '2026-11-17T09:00:00'},
      {'done': false, 'completedAt': '2026-11-10T09:00:00'},
      {'done': true, 'completedAt': 'not a date'},
    ];
    expect(DashboardActivity.completionsInWeek(plan, now: now), 1);
    expect(DashboardActivity.completionsInWeek(plan, now: now, weeksAgo: 1), 2);
    // Two weeks ago is Mon 2 to Sun 8: the Sunday 8 Nov 23:00 completion is inside it.
    expect(DashboardActivity.completionsInWeek(plan, now: now, weeksAgo: 2), 1);
    expect(DashboardActivity.completionsInWeek(plan, now: now, weeksAgo: 3), 0);
  });

  test('inProgressLessons lists only status 1 with a timestamp, newest first',
      () {
    final rows = RecentActivity.inProgressLessons(
      progress: [
        {'id': 'a', 'status': 1, 'updatedAt': '2026-11-14T08:00:00'},
        {'id': 'b', 'status': 1, 'updatedAt': '2026-11-16T08:00:00'},
        {'id': 'c', 'status': 1},
        {'id': 'd', 'status': 2, 'completedAt': '2026-11-16T09:00:00'},
      ],
      nodes: [
        {'id': 'a', 'title': 'الدرس أ'},
        {'id': 'b', 'title': 'الدرس ب'},
      ],
    );
    expect(rows.map((r) => r['title']).toList(), ['الدرس ب', 'الدرس أ']);
  });
}
