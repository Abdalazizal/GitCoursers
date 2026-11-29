import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 't1', 'title': 'مسار أ', 'level': 2, 'parentId': ''},
    {'id': 'l1', 'title': 'درس', 'level': 5, 'parentId': 't1'},
  ];
  final history = <Map<String, dynamic>>[
    {
      'id': 'h1',
      'percent': 50,
      'correct': 1,
      'total': 2,
      'completedAt': '2026-11-12T08:00:00',
      'trackId': ''
    },
    {
      'id': 'h2',
      'percent': 100,
      'correct': 2,
      'total': 2,
      'completedAt': '2026-11-14T08:00:00',
      'trackId': 't1'
    },
    {
      'id': 'h3',
      'percent': 70,
      'correct': 7,
      'total': 10,
      'completedAt': '2026-11-13T08:00:00'
    },
  ];
  final attempts = <Map<String, dynamic>>[
    {
      'id': 'objective_1',
      'percent': 90,
      'correct': 9,
      'total': 10,
      'completedAt': '2026-11-15T08:00:00',
      'trackId': ''
    },
  ];

  test(
      'unlinked assessments include old records without a track, newest first, tagged by source',
      () {
    final rows = ProgressTracking.unlinkedAssessments(history, attempts);
    expect(rows.map((r) => r['id']).toList(), ['objective_1', 'h3', 'h1']);
    expect(rows.map((r) => r['source']).toList(),
        ['objective', 'history', 'history']);
  });

  test('the list is capped by limit', () {
    expect(
        ProgressTracking.unlinkedAssessments(history, attempts, limit: 2)
            .length,
        2);
  });

  test(
      'assigning a track sets it on the one record and leaves the others unchanged',
      () {
    final next =
        ProgressTracking.setAssessmentTrack(history, 'h1', 't1', nodes);
    expect(next.firstWhere((r) => r['id'] == 'h1')['trackId'], 't1');
    expect(next.firstWhere((r) => r['id'] == 'h2')['trackId'], 't1');
    expect(history.firstWhere((r) => r['id'] == 'h1')['trackId'], '');
  });

  test(
      'an assignment to a lesson, an unknown id, or a missing record is refused',
      () {
    expect(
        () => ProgressTracking.setAssessmentTrack(history, 'h1', 'l1', nodes),
        throwsFormatException);
    expect(
        () =>
            ProgressTracking.setAssessmentTrack(history, 'h1', 'ghost', nodes),
        throwsFormatException);
    expect(
        () => ProgressTracking.setAssessmentTrack(
            history, 'missing', 't1', nodes),
        throwsFormatException);
  });

  test('an empty track id clears the assignment', () {
    final cleared =
        ProgressTracking.setAssessmentTrack(history, 'h2', '', nodes);
    expect(cleared.firstWhere((r) => r['id'] == 'h2')['trackId'], '');
  });

  test('an assigned old assessment enters the track percentage', () {
    final assigned =
        ProgressTracking.setAssessmentTrack(history, 'h3', 't1', nodes);
    final summary =
        ProgressTracking.summaries(nodes, const [], assessments: assigned)
            .single;
    // Linked to t1: h2 (100) and h3 (70) average 85. The track has one lesson, not completed: lessons 0%.
    // Weighted: 0.8 * 0 + 0.2 * 85 = 17.
    expect(summary['assessmentPercent'], 85);
    expect(summary['percent'], 17);
  });
}
