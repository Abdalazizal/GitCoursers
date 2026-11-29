import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_urgency.dart';

void main() {
  final now = DateTime(2026, 11, 19, 14, 30);
  Map<String, dynamic> task(String id, String date, [String? start]) => {
        'id': id,
        'date': date,
        'done': false,
        if (start != null) 'startAt': start,
      };

  test('chosen minute is honored; untimed task does not invent a deadline', () {
    final tasks = [
      task('past', '2026-11-19', '2026-11-19T14:29:00'),
      task('future', '2026-11-19', '2026-11-19T14:31:00'),
      task('legacy', '2026-11-19'),
      task('yesterday', '2026-11-18'),
    ];
    expect(HomeUrgency.overdueCount(tasks, now), 2);
    expect(HomeUrgency.rankedOverdue(tasks, now).map((e) => e['id']),
        ['yesterday', 'past']);
    expect(HomeUrgency.filter(tasks, now: now, status: 'overdue').length, 2);
    expect(HomeUrgency.filter(tasks, now: now, status: 'upcoming').length, 2);
  });

  test('completed tasks are not overdue and original records are not mutated',
      () {
    final done = task('done', '2026-11-19', '2026-11-19T10:00:00');
    done['done'] = true;
    final source = task('open', '2026-11-18');
    final result = HomeUrgency.rankedOverdue([done, source], now);
    expect(result.length, 1);
    result.single['date'] = 'changed';
    expect(source['date'], '2026-11-18');
  });

  test('exact deadline at current minute is not yet overdue', () {
    expect(
        HomeUrgency.isOverdue(
            task('equal', '2026-11-19', '2026-11-19T14:30:00'), now),
        false);
  });
}
