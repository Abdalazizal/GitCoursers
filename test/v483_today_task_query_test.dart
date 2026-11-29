import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/features/home/widgets/today_task_query.dart';

void main() {
  final tasks = <Map<String, dynamic>>[
    {
      'id': 'a',
      'title': 'مراجعة الشبكات',
      'notes': 'OSI',
      'priority': 'low',
      'done': false,
      'minutes': 30
    },
    {
      'id': 'b',
      'title': 'حل تمارين',
      'notes': 'TCP',
      'priority': 'urgent',
      'done': true,
      'durationSeconds': 3600
    },
    {
      'id': 'c',
      'title': 'تلخيص',
      'priority': 'high',
      'done': false,
      'minutes': 10
    },
  ];
  test('search includes notes and combines status with priority', () {
    expect(TodayTaskQuery.apply(tasks, search: 'OSI').single['id'], 'a');
    expect(
        TodayTaskQuery.apply(tasks, status: 'done', priority: 'urgent')
            .single['id'],
        'b');
    expect(
        TodayTaskQuery.apply(tasks, status: 'done', priority: 'low'), isEmpty);
  });
  test('priority and duration sort are deterministic without source mutation',
      () {
    expect(TodayTaskQuery.apply(tasks).map((e) => e['id']).toList(),
        ['b', 'c', 'a']);
    expect(TodayTaskQuery.apply(tasks, order: 'duration').first['id'], 'b');
    expect(tasks.first['id'], 'a');
  });
  test('legacy records without priority use normal', () {
    final old = <Map<String, dynamic>>[
      {'id': 'old', 'title': 'قديم', 'done': false}
    ];
    expect(TodayTaskQuery.apply(old, priority: 'normal'), hasLength(1));
  });
}
