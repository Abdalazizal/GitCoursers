import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  final start = DateTime(2027, 1, 2, 10);
  final session = <String, dynamic>{
    'id': 'session-1',
    'title': 'رياضيات',
    'subject': 'رياضيات',
    'startsAt': start.toIso8601String(),
    'durationMinutes': 45,
    'priority': 'high',
    'done': false,
  };
  test('schedules 15 minutes before a future session', () {
    expect(ReminderSchedule.scheduledAt(session, 15, DateTime(2027, 1, 1)),
        start.subtract(const Duration(minutes: 15)));
  });
  test('skips completed or past sessions', () {
    expect(
        ReminderSchedule.scheduledAt(
            {...session, 'done': true}, 15, DateTime(2027, 1, 1)),
        isNull);
    expect(ReminderSchedule.scheduledAt(session, 15, start), isNull);
  });
  test('stable notification identifiers', () {
    expect(ReminderSchedule.notificationId('abc'),
        ReminderSchedule.notificationId('abc'));
    expect(ReminderSchedule.notificationId('abc'), isNonNegative);
  });
}
