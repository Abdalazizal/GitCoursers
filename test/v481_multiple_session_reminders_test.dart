import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  test('multiple leads are deduplicated and sorted without mutating records',
      () {
    final row = <String, dynamic>{
      'reminderLeadsMinutes': [5, 120, 5, 0]
    };
    expect(ReminderSchedule.reminderLeads(row, 15), [120, 5, 0]);
    expect(row['reminderLeadsMinutes'], [5, 120, 5, 0]);
  });
  test('legacy reminder configuration remains supported', () {
    expect(ReminderSchedule.reminderLeads({'reminderMinutesBefore': 30}, 15),
        [30]);
    expect(ReminderSchedule.reminderLeads({}, 15), [15]);
    expect(ReminderSchedule.reminderLeads({'reminderEnabled': false}, 15),
        isEmpty);
  });
  test('invalid reminder arrays do not schedule alarms', () {
    expect(
        ReminderSchedule.reminderLeads({
          'reminderLeadsMinutes': [481]
        }, 15),
        isEmpty);
    expect(
        ReminderSchedule.reminderLeads({
          'reminderLeadsMinutes': [1, 2, 3, 4, 5, 6]
        }, 15),
        isEmpty);
  });
  test('slot IDs are stable and separate from primary alarm', () {
    final primary = ReminderSchedule.notificationIdForSlot('session-1', 0);
    expect(primary, ReminderSchedule.notificationId('session-1'));
    expect(
        ReminderSchedule.notificationIdForSlot('session-1', 1), isNot(primary));
  });
}
