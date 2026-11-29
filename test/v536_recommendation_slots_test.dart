import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_slots.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_actions.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_schedule.dart';

void main() {
  test('suggestions do not overlap timed tasks', () {
    final now = DateTime(2026, 11, 19, 8);
    final tasks = <Map<String, dynamic>>[
      {
        'id': 'busy',
        'title': 'Busy',
        'date': '2026-11-19',
        'startAt': '2026-11-19T08:30:00',
        'minutes': 60,
        'done': false
      },
    ];
    final slots = HomeRecommendationSlots.suggest(
        tasks: tasks, now: now, durationSeconds: 1800, limit: 4);
    expect(slots.first, DateTime(2026, 11, 19, 8));
    expect(slots[1], DateTime(2026, 11, 19, 9, 30));
    expect(slots.length, 4);
  });

  test('completed tasks do not block and no phantom hour for date-only tasks',
      () {
    final now = DateTime(2026, 11, 19, 7);
    final tasks = <Map<String, dynamic>>[
      {
        'id': 'done',
        'date': '2026-11-19',
        'startAt': '2026-11-19T08:00:00',
        'minutes': 60,
        'done': true
      },
      {'id': 'untimed', 'date': '2026-11-19', 'minutes': 60, 'done': false},
    ];
    expect(
        HomeRecommendationSlots.suggest(
                tasks: tasks, now: now, durationSeconds: 1500)
            .first,
        DateTime(2026, 11, 19, 8));
  });

  test('accepted scheduled lesson retains exact clock and rejects collisions',
      () {
    final now = DateTime(2026, 11, 19, 7);
    final row = <String, dynamic>{
      'type': 'lesson',
      'id': 'lesson1',
      'title': 'Lesson',
      'minutes': 25
    };
    final accepted = HomeRecommendationActions.acceptLesson([],
        row: row, now: now, scheduledAt: DateTime(2026, 11, 19, 8, 30));
    expect(
        DayPlanSchedule.start(accepted.single), DateTime(2026, 11, 19, 8, 30));
    expect(
        () => HomeRecommendationActions.acceptLesson([
              {
                'id': 'busy',
                'title': 'Busy',
                'date': '2026-11-19',
                'startAt': '2026-11-19T08:30:00',
                'minutes': 60,
                'done': false
              },
            ], row: row, now: now, scheduledAt: DateTime(2026, 11, 19, 8, 30)),
        throwsFormatException);
  });
}
