import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';

void main() {
  final now = DateTime.utc(2026, 11, 13, 8);
  final before = <Map<String, dynamic>>[
    {'id': 'a', 'title': 'رياضيات', 'date': '2026-11-12', 'done': false},
    {'id': 'b', 'title': 'فيزياء', 'date': '2026-11-13', 'done': true},
  ];
  test('logs user intent with stable ids and without mutating source', () {
    final after = <Map<String, dynamic>>[
      {...before[0], 'done': true},
      {...before[1], 'date': '2026-11-14'},
      {'id': 'c', 'title': 'كيمياء', 'date': '2026-11-15', 'done': false},
    ];
    final events = HomeEventLog.forPlanChange(
        previous: before, updated: after, existing: [], now: now);
    expect(
        events.map((r) => r['kind']), ['completed', 'rescheduled', 'created']);
    expect(events.map((r) => r['id']).toSet().length, 3);
    expect(HomeEventLog.validate(events), isEmpty);
    expect(before[0]['done'], false);
    expect(events.every((e) => e['at'] == now.toIso8601String()), true);
  });
  test('completion and rescheduling in one action record both changes', () {
    final events = HomeEventLog.forPlanChange(
        previous: before,
        updated: [
          {...before[0], 'done': true, 'date': '2026-11-14'},
          before[1],
        ],
        existing: [],
        now: now);
    expect(events.map((r) => r['kind']).toList(), ['completed', 'rescheduled']);
  });

  test('rejects duplicated event identifiers and impossible records', () {
    final record = {
      'id': 'x',
      'kind': 'completed',
      'entityId': 'a',
      'title': 'درس',
      'at': now.toIso8601String()
    };
    expect(
        HomeEventLog.validate([
          record,
          {...record}
        ]),
        isNotEmpty);
    expect(
        HomeEventLog.validate([
          {...record, 'at': '???'}
        ]),
        isNotEmpty);
  });
}
