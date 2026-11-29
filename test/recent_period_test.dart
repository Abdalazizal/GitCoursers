import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/recent_activity.dart';

void main() {
  final now = DateTime(2026, 11, 16, 12);
  final rows = <Map<String, String>>[
    {'kind': 'task', 'at': '2026-11-16T09:00:00.000'},
    {'kind': 'task', 'at': '2026-11-11T09:00:00.000'},
    {'kind': 'task', 'at': '2026-11-09T09:00:00.000'},
    {'kind': 'task', 'at': 'not a date'},
  ];

  test('today keeps only rows from the current day', () {
    expect(RecentActivity.inPeriod(rows, 'today', now).length, 1);
  });

  test(
      'week keeps the last seven days including today, and drops unreadable times',
      () {
    final kept = RecentActivity.inPeriod(rows, 'week', now);
    expect(kept.length, 2);
    expect(kept.every((r) => r['at'] != 'not a date'), isTrue);
  });

  test('all keeps every row without checking time', () {
    expect(RecentActivity.inPeriod(rows, 'all', now).length, 4);
  });
}
