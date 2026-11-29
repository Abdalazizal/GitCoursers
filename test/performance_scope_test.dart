import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  final now = DateTime(2026, 11, 16, 12);
  final nodes = <Map<String, dynamic>>[
    {'id': 'm', 'title': 'الرياضيات', 'level': 1, 'parentId': ''},
    {'id': 'n1', 'title': 'الدرس الأول', 'level': 5, 'parentId': 'm'},
    {'id': 'n2', 'title': 'درس آخر', 'level': 0, 'parentId': ''},
  ];
  final plan = <Map<String, dynamic>>[
    {'title': 'أ', 'done': true, 'completedAt': '2026-11-16T09:00:00'},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'n1', 'status': 2, 'completedAt': '2026-11-12T08:00:00'},
    {'id': 'n2', 'status': 2, 'completedAt': '2026-11-13T08:00:00'},
  ];
  final assessments = <Map<String, dynamic>>[
    {
      'completedAt': '2026-11-13T07:00:00',
      'percent': 50,
      'bySubject': {
        'الرياضيات': {'total': 2, 'correct': 1}
      }
    },
    {
      'completedAt': '2026-11-14T07:00:00',
      'percent': 90,
      'bySubject': {
        'الفيزياء': {'total': 2, 'correct': 2}
      }
    },
  ];

  test('subjects combine level-1 graph titles and assessment subjects, sorted',
      () {
    expect(
        PerformanceIndicators.subjects(nodes: nodes, assessments: assessments),
        ['الرياضيات', 'الفيزياء']);
  });

  test(
      'a chosen subject keeps only its lessons and assessments and drops tasks',
      () {
    final scope = PerformanceIndicators.scoped(
        plan: plan,
        progress: progress,
        assessments: assessments,
        nodes: nodes,
        subject: 'الرياضيات');
    expect(scope['plan'], isEmpty);
    expect(scope['progress']!.single['id'], 'n1');
    expect(scope['assessments']!.single['percent'], 50);
  });

  test('all keeps every record', () {
    final scope = PerformanceIndicators.scoped(
        plan: plan,
        progress: progress,
        assessments: assessments,
        nodes: nodes,
        subject: 'all');
    expect(scope['plan']!.length, 1);
    expect(scope['progress']!.length, 2);
    expect(scope['assessments']!.length, 2);
    expect(
        PerformanceIndicators.counts(
            plan: scope['plan']!,
            progress: scope['progress']!,
            assessments: scope['assessments']!,
            now: now,
            days: 7)['lessons'],
        2);
  });
}
