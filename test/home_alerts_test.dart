import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_alerts.dart';

void main() {
  final now = DateTime(2026, 11, 13, 9);
  final plan = [
    {'id': 'overdue', 'title': 'متأخرة', 'date': '2026-11-10', 'done': false},
    {'id': 'today', 'title': 'اليوم', 'date': '2026-11-13', 'done': false},
    {'id': 'done', 'title': 'مكتملة', 'date': '2026-11-13', 'done': true},
  ];
  test('in-app alerts sort outstanding deadlines, preserve other records', () {
    final feed = HomeAlerts.upcoming(
        plan: plan, sessions: const [], snoozes: const [], now: now);
    expect(feed.map((e) => e['id']), ['task:overdue', 'task:today']);
    expect(feed.first['overdue'], true);
  });
  test('snooze is local, validated and hides only the selected alert', () {
    final result = HomeAlerts.snooze(
        const [], 'task:overdue', now.add(const Duration(hours: 2)));
    expect(HomeAlerts.validateSnoozes(result), isEmpty);
    final feed = HomeAlerts.upcoming(
        plan: plan, sessions: const [], snoozes: result, now: now);
    expect(feed.map((e) => e['id']), ['task:today']);
    expect(
        HomeAlerts.upcoming(
                plan: plan,
                sessions: const [],
                snoozes: result,
                now: now.add(const Duration(hours: 3)))
            .length,
        2);
  });
}
