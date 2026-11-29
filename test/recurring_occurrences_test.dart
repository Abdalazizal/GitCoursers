import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/recurring_sessions.dart';

void main() {
  final session = <String, dynamic>{
    'id': 'series1',
    'title': 'رياضيات',
    'subject': 'رياضيات',
    'startsAt': '2026-11-01T09:00:00.000',
    'durationMinutes': 45,
    'priority': 'normal',
    'category': 'study',
    'repeat': 'daily',
    'done': false,
  };
  test('completion of one occurrence preserves subsequent days', () {
    final key =
        RecurringSessions.occurrenceKey(session, DateTime(2026, 11, 2, 9));
    final updated =
        RecurringSessions.updateOccurrence(session, key, {'done': true});
    final result = RecurringSessions.expand(
        [updated], DateTime(2026, 11, 1), DateTime(2026, 11, 4, 23, 59, 59));
    expect(result.length, 3);
    expect(result.any((e) => e['occurrenceKey'] == key), isFalse);
  });
  test('editing a single date leaves other occurrences unchanged', () {
    final key =
        RecurringSessions.occurrenceKey(session, DateTime(2026, 11, 2, 9));
    final updated = RecurringSessions.updateOccurrence(session, key, {
      'title': 'مراجعة',
      'startsAt': '2026-11-02T11:00:00.000',
    });
    final result = RecurringSessions.expand(
        [updated], DateTime(2026, 11, 1), DateTime(2026, 11, 4, 23, 59, 59));
    expect(result.singleWhere((e) => e['occurrenceKey'] == key)['title'],
        'مراجعة');
    expect(result.singleWhere((e) => e['occurrenceKey'] == key)['startsAt'],
        '2026-11-02T11:00:00.000');
    expect(result.where((e) => e['title'] == 'رياضيات').length, 3);
  });
}
