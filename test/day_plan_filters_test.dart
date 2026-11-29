import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_filters.dart';

void main() {
  final plan = [
    {'id': 'p1', 'nodeId': 'manual:abc'},
    {'id': 'p2', 'nodeId': 'lesson_1'},
  ];

  test(
      'activity kind follows the plan task: manual tasks and learning-graph tasks',
      () {
    expect(DayPlanFilters.activityKind({'sourcePlanId': 'p1'}, plan), 'manual');
    expect(
        DayPlanFilters.activityKind({'sourcePlanId': 'p2'}, plan), 'learning');
  });

  test('a session with no linked or missing task has no kind', () {
    expect(DayPlanFilters.activityKind({'sourcePlanId': 'gone'}, plan), isNull);
    expect(DayPlanFilters.activityKind({}, plan), isNull);
  });

  test('source separates task-linked sessions from standalone ones', () {
    expect(
        DayPlanFilters.matchesSource({'sourcePlanId': 'p1'}, 'linked'), isTrue);
    expect(DayPlanFilters.matchesSource({'sourcePlanId': 'p1'}, 'standalone'),
        isFalse);
    expect(DayPlanFilters.matchesSource({}, 'standalone'), isTrue);
    expect(DayPlanFilters.matchesSource({}, 'all'), isTrue);
  });
}
