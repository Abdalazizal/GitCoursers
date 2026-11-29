import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  test('legacy ID of an empty session is the masked FNV offset, 18652613', () {
    expect(ReminderSchedule.legacyNotificationId(null), 18652613);
    expect(ReminderSchedule.legacyNotificationId(''), 18652613);
  });

  test('the new ID of the same session is moved above the legacy range', () {
    expect(ReminderSchedule.notificationId(''), 118652613);
    expect(
        ReminderSchedule.notificationId('') !=
            ReminderSchedule.legacyNotificationId(''),
        isTrue);
  });

  test('project deadline IDs and the review ID are reserved', () {
    expect(ReminderSchedule.isReservedId(20260317), isTrue);
    expect(ReminderSchedule.isReservedId(40000000), isTrue);
    expect(ReminderSchedule.isReservedId(40000059), isTrue);
    expect(ReminderSchedule.isReservedId(40000060), isFalse);
    expect(ReminderSchedule.isReservedId(118652613), isFalse);
    expect(ReminderSchedule.isReservedId(18652613), isFalse);
  });
}
