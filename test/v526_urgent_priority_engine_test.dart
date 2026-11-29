import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/urgent_priority_engine.dart';

void main() {
  final now = DateTime(2026, 11, 19, 14, 30);
  Map<String, dynamic> task(String id, String day,
          {String? start, int seconds = 1800, bool done = false}) =>
      {
        'id': id,
        'title': id,
        'date': day,
        'done': done,
        'durationSeconds': seconds,
        if (start != null) 'startAt': start,
      };

  test('overdue ranks before upcoming; completed is excluded', () {
    final rows = UrgentPriorityEngine.assess([
      task('future', '2026-11-19', start: '2026-11-19T15:00:00'),
      task('past', '2026-11-19', start: '2026-11-19T14:00:00'),
      task('done', '2026-11-18', done: true),
    ], now);
    expect(rows.map((r) => r['id']), ['past', 'future']);
    expect(rows.first['priorityRisk'], 'high');
  });

  test('conflicting tasks get an explainable risk boost', () {
    final rows = UrgentPriorityEngine.assess([
      task('a', '2026-11-19', start: '2026-11-19T16:00:00', seconds: 3600),
      task('b', '2026-11-19', start: '2026-11-19T16:30:00'),
    ], now);
    expect(UrgentPriorityEngine.summary(rows)['conflicted'], 2);
    expect(
        rows.every((r) => (r['priorityReasons'] as List)
            .any((reason) => reason.toString().contains('تعارض'))),
        true);
  });

  test('date-only tasks have no invented minute deadline', () {
    final rows = UrgentPriorityEngine.assess([
      task('legacy', '2026-11-19'),
    ], now);
    expect(rows.single['minutesToDeadline'], isNull);
    expect(rows.single['priorityScore'], 25);
  });

  test('assessment does not mutate original tasks', () {
    final original = task('a', '2026-11-18');
    UrgentPriorityEngine.assess([original], now).first['title'] = 'changed';
    expect(original['title'], 'a');
    expect(original.containsKey('priorityScore'), false);
  });
}
