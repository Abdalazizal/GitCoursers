import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/recurring_sessions.dart';

void main() {
  final session = <String, dynamic>{
    'id': 'one',
    'title': 'رياضيات',
    'startsAt': '2026-11-10T09:00:00',
    'durationMinutes': 45,
    'priority': 'normal',
    'repeat': 'daily',
  };
  test('daily recurrence expands with unique IDs', () {
    final items = RecurringSessions.expand(
        [session], DateTime(2026, 11, 11), DateTime(2026, 11, 13, 23));
    expect(items.length, 3);
    expect(items.map((e) => e['id']).toSet().length, 3);
  });
  test('weekly recurrence only repeats every seven days', () {
    final items = RecurringSessions.expand([
      {...session, 'repeat': 'weekly'}
    ], DateTime(2026, 11, 10), DateTime(2026, 11, 25));
    expect(items.length, 3);
  });
  test('single session does not recur', () {
    final items = RecurringSessions.expand([
      {...session, 'repeat': 'none'}
    ], DateTime(2026, 11, 10), DateTime(2026, 11, 25));
    expect(items.length, 1);
  });
}
