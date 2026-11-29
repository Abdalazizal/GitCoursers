import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/reminder_schedule.dart';

void main() {
  test('an empty or missing session id hashes to a hand-computed study ID', () {
    // FNV offset basis 0x811c9dc5 masked to 31 bits is 0x011c9dc5 = 18652613.
    // That is below the span, so the ID is 100000000 + 18652613.
    expect(ReminderSchedule.notificationId(null), 118652613);
    expect(ReminderSchedule.notificationId(''), 118652613);
  });

  test('study IDs never reach the project range or the review ID', () {
    const projectLow = 40000000;
    const projectHigh = 40000059;
    const reviewId = 20260317;
    for (var i = 0; i < 2000; i++) {
      final id = ReminderSchedule.notificationId('session_$i');
      expect(id >= ReminderSchedule.minNotificationId, isTrue,
          reason: 'session_$i');
      expect(id <= 0x7fffffff, isTrue, reason: 'session_$i');
      expect(id >= projectLow && id <= projectHigh, isFalse,
          reason: 'session_$i');
      expect(id == reviewId, isFalse, reason: 'session_$i');
    }
  });

  test('the same session ID always gives the same notification ID', () {
    expect(ReminderSchedule.notificationId('abc'),
        ReminderSchedule.notificationId('abc'));
    expect(
        ReminderSchedule.notificationId('abc') ==
            ReminderSchedule.notificationId('abd'),
        isFalse);
  });

  test(
      'the lowest study ID is the constant, and the constant sits above the reserved ranges',
      () {
    expect(ReminderSchedule.minNotificationId, 100000000);
    expect(ReminderSchedule.minNotificationId > 40000059, isTrue);
    expect(ReminderSchedule.minNotificationId > 20260317, isTrue);
  });
}
