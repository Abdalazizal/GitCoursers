import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/dashboard_activity.dart';

void main() {
  test('weekly completions use actual recorded date and ignore invalid dates',
      () {
    final rows = [
      {'done': true, 'completedAt': '2026-11-09T10:00:00'},
      {'done': true, 'completedAt': '2026-11-09T12:00:00'},
      {'done': true, 'completedAt': '2026-11-12T09:00:00'},
      {'done': true, 'completedAt': 'invalid'},
      {'done': false, 'completedAt': '2026-11-10T09:00:00'},
    ];
    expect(
        DashboardActivity.completionsThisWeek(rows,
            now: DateTime(2026, 11, 13)),
        [2, 0, 0, 1, 0, 0, 0]);
  });

  test('upcoming tasks exclude completed, past and invalid tasks', () {
    final rows = [
      {'id': 'later', 'date': '2026-11-15', 'done': false},
      {'id': 'past', 'date': '2026-11-12', 'done': false},
      {'id': 'today', 'date': '2026-11-13', 'done': false},
      {'id': 'done', 'date': '2026-11-14', 'done': true},
      {'id': 'bad', 'date': 'bad', 'done': false},
      {'id': 'overflow', 'date': '2026-02-31', 'done': false},
    ];
    expect(
        DashboardActivity.upcoming(rows, now: DateTime(2026, 11, 13))
            .map((e) => e['id'])
            .toList(),
        ['today', 'later']);
    expect(
        DashboardActivity.upcoming(rows, now: DateTime(2026, 11, 13))
            .any((e) => e['id'] == 'overflow'),
        isFalse);
    expect(DashboardActivity.ratio(2, 4), 0.5);
    expect(DashboardActivity.ratio(0, 0), 0);
  });
}
