import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_queue.dart';

void main() {
  final now = DateTime(2026, 11, 19);
  test('workload separates pending, completed and overdue time', () {
    final rows = <Map<String, dynamic>>[
      {'date': '2026-11-18', 'minutes': 30, 'done': false},
      {'date': '2026-11-20', 'durationSeconds': 90, 'done': false},
      {'date': '2026-11-19', 'minutes': 10, 'done': true},
    ];
    final snapshot = rows.map((r) => {...r}).toList();
    final result = StudentDashboardQueue.workload(rows, now);
    expect(result['totalSeconds'], 2490);
    expect(result['pendingSeconds'], 1890);
    expect(result['overdueSeconds'], 1800);
    expect(result['completionPercent'], 33);
    expect(rows, snapshot);
  });

  test('invalid duration cannot distort workload', () {
    final result = StudentDashboardQueue.workload([
      {'durationSeconds': -1},
      {'minutes': 'bad'},
      {'durationSeconds': 100, 'done': true},
    ], now);
    expect(result['invalidDuration'], 2);
    expect(result['completionPercent'], 100);
  });

  test('matching count is independent of page limit', () {
    final rows = List.generate(
        31,
        (i) => <String, dynamic>{
              'id': '$i',
              'title': 'درس $i',
              'date': '2026-11-19',
              'done': false,
            });
    expect(StudentDashboardQueue.matchingCount(rows, now: now), 31);
    expect(StudentDashboardQueue.select(rows, now: now).length, 12);
  });
}
