import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/notifications/notification_policy.dart';

void main() {
  test('quiet hours cross midnight', () {
    expect(NotificationPolicy.inQuietHours(DateTime(2026, 11, 12, 23), 22, 7),
        true);
    expect(NotificationPolicy.inQuietHours(DateTime(2026, 11, 13, 6), 22, 7),
        true);
    expect(NotificationPolicy.inQuietHours(DateTime(2026, 11, 13, 8), 22, 7),
        false);
  });
  test('quiet alert is dropped if session begins before quiet hours end', () {
    final now = DateTime(2026, 11, 12, 20);
    final session = <String, dynamic>{
      'title': 'رياضيات',
      'startsAt': DateTime(2026, 11, 12, 23).toIso8601String(),
      'durationMinutes': 45,
      'priority': 'normal',
      'done': false
    };
    expect(
        NotificationPolicy.studyAlert(session, now,
            enabled: true, minutesBefore: 15, quietStart: 22, quietEnd: 7),
        isNull);
  });
  test('outside quiet hours alert remains scheduled', () {
    final now = DateTime(2026, 11, 12, 8);
    final session = <String, dynamic>{
      'title': 'رياضيات',
      'startsAt': DateTime(2026, 11, 12, 10).toIso8601String(),
      'durationMinutes': 45,
      'priority': 'normal',
      'done': false
    };
    expect(
        NotificationPolicy.studyAlert(session, now,
            enabled: true, minutesBefore: 15, quietStart: 22, quietEnd: 7),
        DateTime(2026, 11, 12, 9, 45));
  });
}
