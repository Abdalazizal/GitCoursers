import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 't1', 'title': 'المسار أ', 'level': 2, 'parentId': ''},
    {'id': 't2', 'title': 'المسار ب', 'level': 2, 'parentId': ''},
    {'id': 'n1', 'title': 'درس', 'level': 5, 'parentId': 't1'},
  ];
  final assessments = <Map<String, dynamic>>[
    {
      'id': 'a',
      'trackId': 't1',
      'percent': 80,
      'bySubject': {
        'الرياضيات': {'total': 1, 'correct': 1}
      }
    },
    {
      'id': 'b',
      'trackId': '',
      'percent': 40,
      'bySubject': {
        'الرياضيات': {'total': 1, 'correct': 0}
      }
    },
    {
      'id': 'c',
      'trackId': 't2',
      'percent': 60,
      'bySubject': {
        'الفيزياء': {'total': 1, 'correct': 1}
      }
    },
  ];

  test('a chosen track keeps only assessments linked to that track', () {
    final scope = PerformanceIndicators.scoped(
        plan: const [],
        progress: const [],
        assessments: assessments,
        nodes: nodes,
        subject: 'all',
        track: 'المسار أ');
    expect(scope['assessments']!.map((a) => a['id']).toList(), ['a']);
  });

  test('untracked assessments are excluded when any track is chosen', () {
    final scope = PerformanceIndicators.scoped(
        plan: const [],
        progress: const [],
        assessments: assessments,
        nodes: nodes,
        subject: 'all',
        track: 'المسار ب');
    expect(scope['assessments']!.map((a) => a['id']).toList(), ['c']);
  });

  test('a track and a subject both apply to assessments', () {
    final scope = PerformanceIndicators.scoped(
        plan: const [],
        progress: const [],
        assessments: assessments,
        nodes: nodes,
        subject: 'الرياضيات',
        track: 'المسار أ');
    expect(scope['assessments']!.map((a) => a['id']).toList(), ['a']);
    final none = PerformanceIndicators.scoped(
        plan: const [],
        progress: const [],
        assessments: assessments,
        nodes: nodes,
        subject: 'الفيزياء',
        track: 'المسار أ');
    expect(none['assessments'], isEmpty);
  });

  test('with no track chosen every assessment is kept', () {
    final scope = PerformanceIndicators.scoped(
        plan: const [],
        progress: const [],
        assessments: assessments,
        nodes: nodes,
        subject: 'all');
    expect(scope['assessments']!.length, 3);
  });
}
