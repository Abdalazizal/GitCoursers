import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/review_notification_schedule.dart';

void main() {
  final now = DateTime(2026, 11, 12, 12);
  final questions = <Map<String, dynamic>>[
    {'id': 'q1', 'field0': 'سؤال', 'field1': 'إجابة'}
  ];
  test('due questions schedule at chosen hour', () {
    final when = ReviewNotificationSchedule.next(
        questions: questions,
        states: [],
        now: now,
        preferences: {'review': true, 'reviewHour': 18, 'reviewMinute': 30});
    expect(when, DateTime(2026, 11, 12, 18, 30));
  });
  test('disabled review does not schedule', () {
    expect(
        ReviewNotificationSchedule.next(
            questions: questions,
            states: [],
            now: now,
            preferences: {'review': false}),
        isNull);
  });
  test('future due date waits until due', () {
    final when = ReviewNotificationSchedule.next(
        questions: questions,
        states: [
          {'id': 'id:q1', 'nextDue': '2026-11-15T09:00:00'}
        ],
        now: now,
        preferences: {'reviewHour': 18});
    expect(when, DateTime(2026, 11, 15, 18));
  });
}
