import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  final now = DateTime(2026, 11, 19, 8);
  final session = <String, dynamic>{
    'id': 'precision-1',
    'title': 'جلسة اختبار',
    'startsAt': DateTime(2026, 11, 19, 12).toIso8601String(),
    'durationMinutes': 45,
    'priority': 'normal',
    'category': 'study',
    'done': false,
  };
  test('custom 73 minute lead schedules a real future reminder', () {
    expect(ReminderSchedule.scheduledAt(session, 73, now),
        DateTime(2026, 11, 19, 10, 47));
  });
  test('zero-minute lead schedules at session start', () {
    expect(ReminderSchedule.scheduledAt(session, 0, now),
        DateTime(2026, 11, 19, 12));
  });
  test('8-hour maximum and invalid values', () {
    expect(
        ReminderSchedule.scheduledAt(session, 480, DateTime(2026, 11, 19, 3)),
        DateTime(2026, 11, 19, 4));
    expect(ReminderSchedule.scheduledAt(session, 481, now), isNull);
    expect(ReminderSchedule.scheduledAt(session, -1, now), isNull);
  });
  test('completed sessions do not schedule alarms', () {
    expect(ReminderSchedule.scheduledAt({...session, 'done': true}, 73, now),
        isNull);
  });
}
