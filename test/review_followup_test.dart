import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/review_followup.dart';
import 'package:smart_horizons_academy/core/learning/plan_calendar_bridge.dart';

void main() {
  final plan = <Map<String, dynamic>>[
    {
      'id': 'r1',
      'nodeId': 'n1',
      'title': 'Review 1',
      'date': '2026-11-10',
      'minutes': 30,
      'done': false,
      'source': 'assessment_review'
    },
    {
      'id': 'r2',
      'nodeId': 'n2',
      'title': 'Review 2',
      'date': '2026-11-14',
      'minutes': 30,
      'done': true,
      'source': 'assessment_review'
    },
    {
      'id': 's1',
      'nodeId': 'n3',
      'title': 'Study',
      'date': '2026-11-14',
      'minutes': 30,
      'done': false
    },
  ];

  test('reports only review tasks, including overdue unfinished reviews', () {
    final stats = ReviewFollowup.summary(plan, today: DateTime(2026, 11, 13));
    expect(stats['total'], 2);
    expect(stats['completed'], 1);
    expect(stats['overdue'], 1);
    expect(stats['completionPercent'], 50);
  });

  test('calendar import excludes ordinary tasks and completed reviews', () {
    final sessions =
        PlanCalendarBridge.merge([], ReviewFollowup.reviewTasks(plan));
    expect(sessions.length, 1);
    expect(sessions.single['sourcePlanId'], 'r1');
    expect(
        PlanCalendarBridge.merge(sessions, ReviewFollowup.reviewTasks(plan))
            .length,
        1);
  });

  test('rejects invalid plan data rather than silently dropping it', () {
    expect(
        () => ReviewFollowup.summary([
              {'id': 'broken'}
            ]),
        throwsFormatException);
  });
}
