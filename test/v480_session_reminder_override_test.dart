import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  final start = DateTime(2026, 12, 1, 12);
  final session = <String, dynamic>{
    'id': 'session-1',
    'title': 'رياضيات',
    'startsAt': start.toIso8601String(),
    'durationMinutes': 45,
    'priority': 'normal',
    'category': 'study',
    'done': false,
  };
  test('per-session lead overrides global lead', () {
    final when = ReminderSchedule.scheduledAt(
        {...session, 'reminderMinutesBefore': 75},
        15,
        DateTime(2026, 12, 1, 8));
    expect(when, start.subtract(const Duration(minutes: 75)));
  });
  test('disabled session never generates reminder', () {
    expect(
        ReminderSchedule.scheduledAt({...session, 'reminderEnabled': false}, 15,
            DateTime(2026, 12, 1, 8)),
        isNull);
  });
  test('invalid session override fails closed', () {
    expect(
        ReminderSchedule.scheduledAt({...session, 'reminderMinutesBefore': 500},
            15, DateTime(2026, 12, 1, 8)),
        isNull);
  });
}
