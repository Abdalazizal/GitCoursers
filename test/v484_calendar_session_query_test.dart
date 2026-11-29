import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/calendar_session_query.dart';

void main() {
  final rows = <Map<String, dynamic>>[
    {
      'id': '1',
      'title': 'رياضيات',
      'subject': 'جبر',
      'startsAt': '2026-11-19T09:00:00',
      'priority': 'high',
      'done': false
    },
    {
      'id': '2',
      'title': 'لغة',
      'subject': 'عربي',
      'startsAt': '2026-11-18T10:00:00',
      'priority': 'urgent',
      'done': true
    },
    {
      'id': '3',
      'title': 'فيزياء',
      'notes': 'تجربة مختبر',
      'startsAt': '2026-11-20T10:00:00',
      'priority': 'low',
      'done': false
    },
  ];
  test('searches subject and notes without mutating stored rows', () {
    expect(CalendarSessionQuery.apply(rows, search: 'جبر').single['id'], '1');
    expect(CalendarSessionQuery.apply(rows, search: 'مختبر').single['id'], '3');
    expect(rows.first['id'], '1');
  });
  test('combines completion and priority filters', () {
    expect(
        CalendarSessionQuery.apply(rows, status: 'done', priority: 'urgent')
            .single['id'],
        '2');
    expect(
        CalendarSessionQuery.apply(rows, status: 'pending', priority: 'urgent'),
        isEmpty);
  });
  test('sorts priority and date deterministically', () {
    expect(
        CalendarSessionQuery.apply(rows, order: 'priority').first['id'], '2');
    expect(CalendarSessionQuery.apply(rows).first['id'], '2');
  });
  test('handles missing optional fields safely', () {
    expect(
        CalendarSessionQuery.apply([
          {'id': 'old'}
        ], search: 'x'),
        isEmpty);
    expect(
        CalendarSessionQuery.apply([
          {'id': 'old'}
        ]).length,
        1);
  });
}
