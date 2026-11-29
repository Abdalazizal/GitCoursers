import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/widgets/today_task_query.dart';

void main() {
  final rows = <Map<String, dynamic>>[
    {
      'id': 'a',
      'title': 'قديم',
      'date': '2026-11-17',
      'done': false,
      'priority': 'urgent',
      'notes': 'مراجعة'
    },
    {
      'id': 'b',
      'title': 'اليوم',
      'date': '2026-11-18',
      'done': false,
      'priority': 'normal'
    },
    {
      'id': 'c',
      'title': 'غدًا',
      'date': '2026-11-19',
      'done': false,
      'priority': 'high'
    },
    {
      'id': 'd',
      'title': 'منجز',
      'date': '2026-11-16',
      'done': true,
      'priority': 'low'
    },
  ];
  final reference = DateTime(2026, 11, 18);
  test('overdue excludes completed records', () {
    expect(
        TodayTaskQuery.apply(rows,
                timeScope: 'overdue', referenceDate: reference)
            .map((r) => r['id']),
        ['a']);
  });
  test('today and upcoming scopes are independent', () {
    expect(
        TodayTaskQuery.apply(rows, timeScope: 'today', referenceDate: reference)
            .single['id'],
        'b');
    expect(
        TodayTaskQuery.apply(rows,
                timeScope: 'upcoming', referenceDate: reference)
            .single['id'],
        'c');
  });
  test('filters compose with search and priority', () {
    expect(
        TodayTaskQuery.apply(rows,
                timeScope: 'overdue',
                referenceDate: reference,
                search: 'مراجعة',
                priority: 'urgent')
            .single['id'],
        'a');
  });
  test('date ordering and incomplete-first ordering are deterministic', () {
    expect(TodayTaskQuery.apply(rows, order: 'date').first['id'], 'd');
    expect(TodayTaskQuery.apply(rows, order: 'status').last['id'], 'd');
  });
  test('query never mutates source order', () {
    TodayTaskQuery.apply(rows, order: 'date');
    expect(rows.map((r) => r['id']), ['a', 'b', 'c', 'd']);
  });
}
