import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/recurring_sessions.dart';

void main() {
  test('restoring one completed occurrence preserves other exceptions', () {
    final series = <String, dynamic>{
      'id': 'a',
      'title': 'رياضيات',
      'subject': 'رياضيات',
      'startsAt': '2026-11-01T09:00:00',
      'durationMinutes': 45,
      'priority': 'normal',
      'repeat': 'daily',
      'done': false,
    };
    final first =
        RecurringSessions.occurrenceKey(series, DateTime(2026, 11, 1, 9));
    final second =
        RecurringSessions.occurrenceKey(series, DateTime(2026, 11, 2, 9));
    final updated = RecurringSessions.updateOccurrence(
        RecurringSessions.updateOccurrence(series, first, {'done': true}),
        second,
        {'cancelled': true});
    expect(RecurringSessions.archived([updated]).length, 2);
    final restored = RecurringSessions.restoreOccurrence(updated, first);
    expect(RecurringSessions.archived([restored]).length, 1);
    expect(RecurringSessions.archived([restored]).first['cancelled'], true);
    final expanded = RecurringSessions.expand(
        [restored], DateTime(2026, 11, 1), DateTime(2026, 11, 3));
    expect(expanded.any((e) => e['occurrenceKey'] == first), true);
    expect(expanded.any((e) => e['occurrenceKey'] == second), false);
  });

  test('progress distinguishes completed and cancelled sessions', () {
    final series = <String, dynamic>{
      'id': 'b',
      'title': 'قراءة',
      'subject': 'لغة',
      'startsAt': '2026-11-01T09:00:00',
      'durationMinutes': 45,
      'priority': 'normal',
      'repeat': 'daily',
      'done': false,
    };
    final key =
        RecurringSessions.occurrenceKey(series, DateTime(2026, 11, 1, 9));
    final updated =
        RecurringSessions.updateOccurrence(series, key, {'done': true});
    final progress = RecurringSessions.progress(
        [updated], DateTime(2026, 11, 1), DateTime(2026, 11, 2, 23));
    expect(progress['completed'], 1);
    expect(progress['scheduled'], 2);
  });
}
