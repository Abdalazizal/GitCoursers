import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  // Same fixed window as the indicator tests: 10 to 16 November 2026.
  final now = DateTime(2026, 11, 16, 12);
  final plan = <Map<String, dynamic>>[
    {'title': 'أ', 'done': true, 'completedAt': '2026-11-16T09:00:00'},
    {'title': 'ب', 'done': true, 'completedAt': '2026-11-10T08:00:00'},
    {'title': 'ج', 'done': true, 'completedAt': '2026-11-09T08:00:00'},
    {'title': 'د', 'done': false, 'completedAt': '2026-11-11T08:00:00'},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'n1', 'status': 2, 'completedAt': '2026-11-12T08:00:00'},
  ];
  final nodes = <Map<String, dynamic>>[
    {'id': 'n1', 'title': 'الدرس الأول'}
  ];
  final assessments = <Map<String, dynamic>>[
    {'completedAt': '2026-11-13T07:00:00', 'percent': 50},
    {'completedAt': '2026-11-05T07:00:00', 'percent': 80},
  ];

  List<Map<String, String>> rows(String kind) => PerformanceIndicators.sources(
      kind: kind,
      plan: plan,
      progress: progress,
      nodes: nodes,
      assessments: assessments,
      now: now,
      days: 7);

  test('source rows match the counts shown by each indicator, newest first',
      () {
    final tasks = rows('tasks');
    expect(tasks.map((r) => r['title']).toList(), ['أ', 'ب']);
    final lessons = rows('lessons');
    expect(lessons.single['title'], 'الدرس الأول');
    final assessed = rows('assessments');
    expect(assessed.length, 1);
    expect(assessed.single['detail'], '50%');
  });

  test('every source row carries the recorded time it was counted by', () {
    for (final kind in ['tasks', 'lessons', 'assessments']) {
      for (final r in rows(kind)) {
        expect(DateTime.tryParse(r['at'] ?? ''), isNotNull);
      }
    }
  });
}
