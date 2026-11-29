import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_reference.dart';

void main() {
  Map<String, String>? resolve(Map<String, dynamic> event,
          {List<Map<String, dynamic>> assessments = const [],
          List<Map<String, dynamic>> focus = const []}) =>
      HomeActivityReference.resolve(
          event: event,
          tasks: const [],
          nodes: const [],
          progress: const [],
          assessments: assessments,
          focus: focus);

  test('assessment links only to the exact unique attempt', () {
    final event = <String, dynamic>{'type': 'assessment', 'entityId': 'a-2'};
    final rows = <Map<String, dynamic>>[
      {'id': 'a-1', 'percent': 30},
      {'id': 'a-2', 'percent': 75}
    ];
    expect(resolve(event, assessments: rows)?['id'], 'a-2');
    expect(resolve(event, assessments: [rows.last, rows.last]), isNull);
    expect(resolve(event, assessments: [rows.first]), isNull);
  });

  test('focus links to exact session and rejects timestamp ambiguity', () {
    final event = <String, dynamic>{
      'type': 'focus',
      'timestamp': '2026-11-19T10:30:00Z',
      'practiceAt': '2026-11-19T10:00:00Z'
    };
    final session = <String, dynamic>{
      'id': 'f-2',
      'title': 'جلسة',
      'seconds': 1800,
      'startedAt': '2026-11-19T13:00:00+03:00',
      'endedAt': '2026-11-19T13:30:00+03:00'
    };
    expect(resolve(event, focus: [session])?['id'], 'f-2');
    expect(
        resolve(event, focus: [
          session,
          {...session, 'id': 'f-3'}
        ]),
        isNull);
    expect(
        resolve(event, focus: [
          {...session, 'id': ''}
        ]),
        isNull);
  });
}
