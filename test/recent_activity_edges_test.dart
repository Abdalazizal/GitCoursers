import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/recent_activity.dart';

/// Section 01 item 06 (آخر نشاط): timestamp rules and limits checked by hand.
void main() {
  final plan = <Map<String, dynamic>>[
    {'title': 'أ', 'done': true, 'completedAt': '2026-11-16T09:00:00'},
    {'title': 'ب', 'done': true}, // done without a time: not an activity
    {
      'title': 'ج',
      'done': false,
      'completedAt': '2026-11-15T09:00:00'
    }, // not done: excluded
  ];
  final progress = <Map<String, dynamic>>[
    {
      'id': 'l1',
      'status': 2,
      'updatedAt': '2026-11-16T10:00:00'
    }, // completed needs completedAt
    {'id': 'l2', 'status': 2, 'completedAt': '2026-11-14T08:00:00'},
    {
      'id': 'l3',
      'status': 1,
      'completedAt': '2026-11-16T11:00:00'
    }, // in progress uses updatedAt
    {'id': 'l4', 'status': 1, 'updatedAt': '2026-11-15T08:00:00'},
  ];
  final nodes = <Map<String, dynamic>>[
    {'id': 'l2', 'title': 'درس ب'},
    {'id': 'l4', 'title': 'درس د'},
  ];
  final assessments = <Map<String, dynamic>>[
    {
      'completedAt': '2026-11-13T08:00:00',
      'total': 5,
      'correct': 4,
      'percent': 80
    },
    {
      'completedAt': '2026-11-12T08:00:00',
      'total': '5'
    }, // incomplete numbers: generic detail
  ];

  test('timestamps are read from the field that matches each record state', () {
    final rows = RecentActivity.build(
        plan: plan, progress: progress, nodes: nodes, assessments: assessments);
    expect(rows.map((r) => r['kind']).toList(),
        ['task', 'lesson', 'lesson', 'assessment', 'assessment']);
    expect(rows.map((r) => r['title']).toList(),
        ['أ', 'درس د', 'درس ب', 'تقييم ذاتي', 'تقييم ذاتي']);
    expect(rows.map((r) => r['detail']).toList(),
        ['مهمة منجزة', 'قيد الدراسة', 'مكتمل', '80% (4 من 5)', 'تقييم محفوظ']);
  });

  test('a negative limit returns no rows and a small limit keeps the newest',
      () {
    expect(
        RecentActivity.build(
            plan: plan,
            progress: progress,
            nodes: nodes,
            assessments: assessments,
            limit: -1),
        isEmpty);
    final two = RecentActivity.build(
        plan: plan,
        progress: progress,
        nodes: nodes,
        assessments: assessments,
        limit: 2);
    expect(two.map((r) => r['title']).toList(), ['أ', 'درس د']);
  });

  test('the week period starts exactly six days before today', () {
    final now = DateTime(2026, 11, 16, 12);
    final rows = [
      {'title': 'داخل', 'at': '2026-11-10T00:00:00'},
      {'title': 'خارج', 'at': '2026-11-09T23:59:00'},
    ];
    expect(
        RecentActivity.inPeriod(rows, 'week', now)
            .map((r) => r['title'])
            .toList(),
        ['داخل']);
  });
}
