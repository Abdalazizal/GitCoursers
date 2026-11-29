import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

/// Section 01 item 07 (توصيات التعلم): de-duplication, empty ids and limits checked by hand.
void main() {
  final now = DateTime(2026, 11, 13, 15, 30);
  final tasks = <Map<String, dynamic>>[
    {'id': 't1', 'date': '2026-11-10', 'done': false, 'title': 'متأخرة'},
    {'id': 't2', 'date': '2026-11-10', 'done': true, 'title': 'منجزة متأخرة'},
    {'id': 't3', 'date': '2026-11-13', 'done': true, 'title': 'منجزة اليوم'},
    {'id': 't4', 'date': '2026-11-13', 'done': false, 'title': 'اليوم'},
    {'id': 'x', 'date': '2026-11-09', 'done': false, 'title': 'مهمة x'},
  ];
  final nodes = <Map<String, dynamic>>[
    {'id': 'x', 'title': 'درس x'},
    {'id': 'x', 'title': 'درس مكرر'}, // same id listed twice: one row
    {'id': '', 'title': 'بلا معرف'}, // empty id: no row
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'x', 'status': 1},
    {'id': '', 'status': 1},
  ];
  final weak = <Map<String, dynamic>>[
    {'subject': '', 'percent': 10}, // empty subject: no row
    {'subject': 'عربي', 'percent': 40},
  ];

  List<Map<String, String>> run({int limit = 8}) => HomeHub.recommendations(
      tasks: tasks,
      nodes: nodes,
      progress: progress,
      weakSubjects: weak,
      now: now,
      limit: limit);

  test(
      'finished tasks are skipped, empty ids are skipped, and the same id may appear once per type',
      () {
    final rows = run();
    expect(rows.map((r) => r['title']).toList(),
        ['مهمة x', 'متأخرة', 'اليوم', 'درس x', 'عربي']);
    expect(rows.map((r) => r['type']).toList(),
        ['task', 'task', 'task', 'lesson', 'assessment']);
  });

  test(
      'a limit keeps the highest-priority rows and a negative limit keeps none',
      () {
    expect(run(limit: 1).map((r) => r['title']).toList(), ['مهمة x']);
    expect(run(limit: -1), isEmpty);
  });
}
