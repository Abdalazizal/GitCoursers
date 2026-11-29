import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/student_dashboard_integrity.dart';

void main() {
  test('cross-tool snapshot reports missing references and recorded focus', () {
    final now = DateTime.utc(2026, 11, 19);
    final metrics =
        StudentDashboardIntegrity.summarize(goals: [], tasks: [], journeys: [
      <String, dynamic>{
        'goalId': 'missing',
        'planTaskId': 'gone',
        'steps': [
          <String, dynamic>{'done': true},
          <String, dynamic>{'done': false}
        ]
      }
    ], sessions: [], focus: [
      <String, dynamic>{'seconds': 125, 'endedAt': now.toIso8601String()}
    ], now: now);
    expect(metrics['brokenLinks'], 2);
    expect(metrics['journeyStepsDone'], 1);
    expect(metrics['journeyStepsTotal'], 2);
    expect(metrics['focusSeconds'], 125);
  });

  test('empty datasets yield zero without mutating inputs', () {
    final tasks = <Map<String, dynamic>>[];
    final metrics = StudentDashboardIntegrity.summarize(
        goals: [],
        journeys: [],
        sessions: [],
        focus: [],
        tasks: tasks,
        now: DateTime.utc(2026));
    expect(metrics['activeGoals'], 0);
    expect(metrics['invalidSessions'], 0);
    expect(tasks, isEmpty);
  });
}
