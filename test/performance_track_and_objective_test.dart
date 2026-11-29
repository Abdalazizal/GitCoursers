import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';
import 'package:smart_horizons_academy/core/learning/recent_activity.dart';

void main() {
  final now = DateTime(2026, 11, 16, 12);
  final nodes = <Map<String, dynamic>>[
    {'id': 't', 'title': 'المسار أ', 'level': 2, 'parentId': ''},
    {'id': 'm', 'title': 'الرياضيات', 'level': 1, 'parentId': 't'},
    {'id': 'n1', 'title': 'درس 1', 'level': 5, 'parentId': 'm'},
    {'id': 'n2', 'title': 'درس 2', 'level': 5, 'parentId': ''},
  ];
  final progress = <Map<String, dynamic>>[
    {'id': 'n1', 'status': 2, 'completedAt': '2026-11-12T08:00:00'},
    {'id': 'n2', 'status': 2, 'completedAt': '2026-11-13T08:00:00'},
  ];

  test('ancestorAtLevel finds the track above a subject', () {
    expect(RecentActivity.ancestorAtLevel('n1', nodes, 2), 'المسار أ');
    expect(RecentActivity.ancestorAtLevel('n2', nodes, 2), isNull);
    expect(RecentActivity.subjectFor('n1', nodes), 'الرياضيات');
  });

  test('tracks lists level-2 titles, and a chosen track keeps only its lessons',
      () {
    expect(PerformanceIndicators.tracks(nodes), ['المسار أ']);
    final scope = PerformanceIndicators.scoped(
        plan: const [],
        progress: progress,
        assessments: const [],
        nodes: nodes,
        subject: 'all',
        track: 'المسار أ');
    expect(scope['progress']!.single['id'], 'n1');
  });

  test('objective assessments are excluded from the self-reported average', () {
    final assessments = <Map<String, dynamic>>[
      {
        'grading': 'objective_auto',
        'completedAt': '2026-11-13T07:00:00',
        'percent': 90
      },
      {'completedAt': '2026-11-13T07:00:00', 'percent': 50},
    ];
    expect(
        PerformanceIndicators.averagePercent(
            assessments: assessments, now: now, days: 7),
        50);
  });

  test('objective source rows list only objective attempts', () {
    final assessments = <Map<String, dynamic>>[
      {
        'grading': 'objective_auto',
        'completedAt': '2026-11-13T07:00:00',
        'percent': 90
      },
      {'completedAt': '2026-11-13T07:00:00', 'percent': 50},
    ];
    final rows = PerformanceIndicators.sources(
        kind: 'objective',
        plan: const [],
        progress: const [],
        nodes: const [],
        assessments: assessments,
        now: now,
        days: 7);
    expect(rows.length, 1);
    expect(rows.single['title'], 'تقييم موضوعي');
  });
}
