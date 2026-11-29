import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/notification_preferences.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  test('overnight quiet hours shift to next morning', () {
    final settings = {
      ...NotificationPreferences.defaults(),
      'quietEnabled': true
    };
    expect(
        NotificationPreferences.applyQuietHours(
            DateTime(2026, 11, 12, 23), settings),
        DateTime(2026, 11, 13, 7));
    expect(
        NotificationPreferences.applyQuietHours(
            DateTime(2026, 11, 13, 8), settings),
        DateTime(2026, 11, 13, 8));
  });
  test('quiet hours do not move reminders beyond session end', () {
    final session = <String, dynamic>{
      'id': '1',
      'title': 'مذاكرة',
      'priority': 'normal',
      'startsAt': '2026-11-12T23:30:00',
      'durationMinutes': 45,
      'done': false,
    };
    final settings = {
      ...NotificationPreferences.defaults(),
      'quietEnabled': true
    };
    expect(
        ReminderSchedule.scheduledAt(session, 15, DateTime(2026, 11, 12, 20),
            preferences: settings),
        isNull);
  });
  test('disabled study category produces no notification', () {
    final session = <String, dynamic>{
      'id': '2',
      'title': 'رياضيات',
      'priority': 'high',
      'startsAt': '2026-11-13T14:00:00',
      'durationMinutes': 60,
    };
    expect(
        ReminderSchedule.scheduledAt(session, 15, DateTime(2026, 11, 12),
            preferences: {'study': false}),
        isNull);
  });
}
