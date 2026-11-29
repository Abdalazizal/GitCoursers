import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/home_overview.dart';

void main() {
  test('summary counts completed lessons and overdue tasks', () {
    final result = HomeOverview.summary(
      nodes: [
        {'id': 'a'},
        {'id': 'b'}
      ],
      progress: [
        {'id': 'a', 'status': 2},
        {'id': 'missing', 'status': 2}
      ],
      plan: [
        {'date': '2026-01-01', 'done': false},
        {'date': '2026-01-01', 'done': true},
        {'date': '2026-12-01', 'done': false},
        {'date': '2026-02-31', 'done': false},
        {'date': '2026-00-10', 'done': false},
      ],
      assessments: [{}],
      now: DateTime(2026, 11, 13),
    );
    expect(result['lessonsDone'], 1);
    expect(result['tasksDone'], 1);
    expect(result['overdue'], 1,
        reason: 'invalid calendar dates must not be counted');
    expect(result['assessments'], 1);
  });

  test('timeline is newest first and ignores missing completion times', () {
    final timeline = HomeOverview.timeline([
      {'id': 'old', 'done': true, 'completedAt': '2026-01-01T10:00:00'},
      {'id': 'new', 'done': true, 'completedAt': '2026-02-01T10:00:00'},
      {'id': 'invalid', 'done': true},
      {'id': 'pending', 'done': false, 'completedAt': '2026-03-01T10:00:00'},
    ]);
    expect(timeline.map((e) => e['id']).toList(), ['new', 'old']);
  });
}
