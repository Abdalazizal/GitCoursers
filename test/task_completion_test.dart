import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/task_completion.dart';
import 'package:smart_horizons_academy/core/learning/plan_session_sync.dart';
import 'package:smart_horizons_academy/core/learning/review_outcomes.dart';

void main() {
  final task = <String, dynamic>{
    'id': 'r1',
    'nodeId': 'n1',
    'title': 'مراجعة',
    'date': '2026-10-02',
    'minutes': 30,
    'done': false,
    'source': 'assessment_review'
  };

  test('records completion, retains original timestamp, clears on reopening',
      () {
    final first = TaskCompletion.update(task, true, at: DateTime(2026, 10, 3));
    expect(first['completedAt'], '2026-10-03T00:00:00.000');
    final second =
        TaskCompletion.update(first, true, at: DateTime(2026, 10, 4));
    expect(second['completedAt'], first['completedAt']);
    expect(
        TaskCompletion.update(second, false).containsKey('completedAt'), false);
    expect(task['done'], false);
  });

  test('calendar reconciliation timestamps only newly completed tasks', () {
    final done = PlanSessionSync.reconcile([
      task
    ], [
      {'sourcePlanId': 'r1', 'done': true},
    ], syncedAt: DateTime(2026, 10, 3));
    expect(done.single['done'], true);
    expect(done.single['completedAt'], '2026-10-03T00:00:00.000');
    final again =
        PlanSessionSync.reconcile(done, [], syncedAt: DateTime(2026, 10, 4));
    expect(again.single['completedAt'], done.single['completedAt']);
  });

  test('review comparison prefers recorded completion over scheduled day', () {
    final history = <Map<String, dynamic>>[
      {'completedAt': '2026-10-01T10:00:00', 'total': 10, 'correct': 4},
      {'completedAt': '2026-10-03T10:00:00', 'total': 10, 'correct': 5},
      {'completedAt': '2026-10-05T10:00:00', 'total': 10, 'correct': 8},
    ];
    final completed =
        TaskCompletion.update(task, true, at: DateTime(2026, 10, 4));
    final result = ReviewOutcomes.compare(history: history, plan: [completed]);
    expect(result.single['comparisonBasis'], 'recorded');
    expect(result.single['changePoints'], 30);
  });
}
