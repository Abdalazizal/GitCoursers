import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_doctor.dart';
import 'package:smart_horizons_academy/core/home/home_goals.dart';
import 'package:smart_horizons_academy/core/home/home_journey.dart';

void main() {
  test('goal links are reversible without mutating completed journey steps',
      () {
    final now = DateTime.utc(2026, 11, 18);
    final original = HomeJourney.draft([
      {'id': 'task_1', 'title': 'مراجعة', 'type': 'task', 'score': 10}
    ], minutes: 30, now: now);
    final journeys = <Map<String, dynamic>>[original];
    final linked =
        HomeJourney.linkGoal(journeys, original['id'] as String, 'goal_1');
    expect(linked.single['goalId'], 'goal_1');
    expect(journeys.single.containsKey('goalId'), false);
    expect(
        HomeJourney.linkGoal(linked, original['id'] as String, null)
            .single
            .containsKey('goalId'),
        false);
  });

  test('health check warns for missing goal link but never repairs it', () {
    final now = DateTime.utc(2026, 11, 18);
    final journey =
        HomeJourney.draft([], minutes: 30, goalId: 'deleted_goal', now: now);
    final sources = <String, List<Map<String, dynamic>>>{
      HomeGoals.key: <Map<String, dynamic>>[],
      HomeJourney.key: <Map<String, dynamic>>[journey],
    };
    final results = HomeDoctor.inspect(sources);
    expect(
        results.any((r) =>
            r['key'] == 'goal_journey_links' && r['severity'] == 'warning'),
        true);
    expect(journey['goalId'], 'deleted_goal');
  });
}
