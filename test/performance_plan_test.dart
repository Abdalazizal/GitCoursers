import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/performance_indicators.dart';

void main() {
  // Window for seven days ending 16 November 2026 is 10 to 16.
  final now = DateTime(2026, 11, 16, 12);
  final plan = <Map<String, dynamic>>[
    {'date': '2026-11-12', 'done': true, 'completedAt': '2026-11-12T09:00:00'},
    {'date': '2026-11-14', 'done': false},
    {'date': '2026-11-02', 'done': true, 'completedAt': '2026-11-02T09:00:00'},
  ];
  final assessments = <Map<String, dynamic>>[
    {
      'grading': 'objective_auto',
      'completedAt': '2026-11-13T07:00:00',
      'percent': 70
    },
    {
      'grading': 'self_reported',
      'completedAt': '2026-11-13T07:00:00',
      'percent': 50
    },
  ];

  test(
      'planned counts tasks dated in the window and achieved counts those marked done',
      () {
    final c = PerformanceIndicators.counts(
        plan: plan,
        progress: const [],
        assessments: assessments,
        now: now,
        days: 7);
    expect(c['planned'], 2);
    expect(c['achieved'], 1);
  });

  test('objective assessments are counted separately from self-reported ones',
      () {
    final c = PerformanceIndicators.counts(
        plan: plan,
        progress: const [],
        assessments: assessments,
        now: now,
        days: 7);
    expect(c['objective'], 1);
    expect(c['assessments'], 2);
  });
}
