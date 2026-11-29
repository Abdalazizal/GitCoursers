import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/assessment_trends.dart';

void main() {
  test('sorts valid attempts chronologically and computes point change', () {
    final points = AssessmentTrends.timeline([
      {'completedAt': '2026-11-12T10:00:00', 'total': 4, 'correct': 3},
      {'completedAt': '2026-11-10T10:00:00', 'total': 4, 'correct': 2},
      {'completedAt': 'invalid', 'total': 4, 'correct': 4},
      {'completedAt': '2026-11-11T10:00:00', 'total': 1, 'correct': 2},
    ]);
    expect(points.length, 2);
    expect(points.first['percent'], 50);
    expect(AssessmentTrends.latestChange(points), 25);
  });
  test('supports per-subject trends and rejects invalid scores', () {
    final points = AssessmentTrends.timeline([
      {
        'completedAt': '2026-11-12',
        'bySubject': {
          'رياضيات': {'total': 2, 'correct': 1}
        }
      },
      {
        'completedAt': '2026-11-13',
        'bySubject': {
          'رياضيات': {'total': 0, 'correct': 0}
        }
      },
    ], subject: 'رياضيات');
    expect(points.length, 1);
    expect(AssessmentTrends.latestChange(points), isNull);
  });
  test('review priorities only include low self-reported scores', () {
    expect(
        AssessmentTrends.reviewPriorities([
          {'subject': 'رياضيات', 'percent': 40},
          {'subject': 'علوم', 'percent': 70},
          {'subject': 'لغة', 'percent': 60},
        ]),
        ['رياضيات', 'لغة']);
  });
}
