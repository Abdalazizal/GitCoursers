import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_reference.dart';

void main() {
  final plan = <Map<String, dynamic>>[
    {
      'id': 't-1',
      'title': 'مراجعة الرياضيات',
      'done': false,
      'date': '2026-11-14'
    }
  ];
  Map<String, String>? resolve(Map<String, dynamic> event,
          {List<Map<String, dynamic>>? focus}) =>
      HomeActivityReference.resolve(
        event: event,
        tasks: plan,
        nodes: [],
        progress: [],
        assessments: [],
        focus: focus ?? <Map<String, dynamic>>[],
      );
  test('a task event links only the exact current task ID', () {
    final matched = resolve({'type': 'task', 'entityId': 't-1'});
    expect(matched?['title'], 'مراجعة الرياضيات');
    expect(matched?['date'], '2026-11-14');
    expect(resolve({'type': 'task', 'entityId': 'deleted'}), isNull);
    expect(resolve({'type': 'task', 'title': 'مراجعة الرياضيات'}), isNull);
  });

  test('a focus session matches equivalent timestamps and rejects ambiguity',
      () {
    final event = <String, dynamic>{
      'type': 'focus',
      'timestamp': '2026-11-14T10:30:00.000Z',
      'practiceAt': '2026-11-14T10:00:00.000Z'
    };
    final sessions = <Map<String, dynamic>>[
      {
        'id': 'focus-1',
        'startedAt': '2026-11-14T10:00:00Z',
        'endedAt': '2026-11-14T10:30:00Z',
        'seconds': 1800,
      }
    ];
    expect(resolve(event, focus: sessions)?['id'], 'focus-1');
    expect(
        resolve(event, focus: [
          ...sessions,
          {...sessions.single, 'id': 'focus-2'}
        ]),
        isNull);
    expect(resolve({...event, 'timestamp': 'wrong'}, focus: sessions), isNull);
  });
}
