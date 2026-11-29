import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/plan_session_sync.dart';

void main() {
  final task = <String, dynamic>{
    'id': 'p1',
    'nodeId': 'lesson1',
    'date': '2026-11-13',
    'minutes': 30,
    'done': false
  };
  test('completed linked calendar session completes plan task', () {
    final result = PlanSessionSync.reconcile([
      task
    ], [
      {'id': 's1', 'sourcePlanId': 'p1', 'done': true},
    ]);
    expect(result.single['done'], true);
    expect(task['done'], false);
  });
  test('unrelated and incomplete sessions do not change plan', () {
    final result = PlanSessionSync.reconcile([
      task
    ], [
      {'id': 'other', 'done': true},
      {'id': 's1', 'sourcePlanId': 'p1', 'done': false},
    ]);
    expect(result.single['done'], false);
  });
  test('completion is not undone by deleting calendar appointment', () {
    final completed = {...task, 'done': true};
    expect(PlanSessionSync.reconcile([completed], []).single['done'], true);
  });
  test('statistics count completed and remaining', () {
    final stats = PlanSessionSync.statistics([
      task,
      {...task, 'id': 'p2', 'done': true}
    ]);
    expect(stats['total'], 2);
    expect(stats['completed'], 1);
    expect(stats['remaining'], 1);
  });
}
