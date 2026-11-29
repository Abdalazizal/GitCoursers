import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/review_outcomes.dart';

void main() {
  test('compares valid evaluations around scheduled review date', () {
    final history = [
      {'completedAt': '2026-10-01T10:00:00', 'total': 10, 'correct': 4},
      {'completedAt': '2026-10-04T10:00:00', 'total': 10, 'correct': 7},
    ];
    final plan = [
      {
        'id': 'review:2026-10-02:n1',
        'nodeId': 'n1',
        'title': 'مراجعة درس',
        'date': '2026-10-02',
        'minutes': 30,
        'done': true,
        'source': 'assessment_review'
      },
    ];
    final result = ReviewOutcomes.compare(history: history, plan: plan);
    expect(result.single['changePoints'], 30);
  });

  test('does not compare unfinished reviews or missing follow-up', () {
    final history = [
      {'completedAt': '2026-10-01T10:00:00', 'total': 10, 'correct': 4}
    ];
    final plan = [
      {
        'id': 'r1',
        'nodeId': 'n1',
        'title': 'درس',
        'date': '2026-10-02',
        'minutes': 30,
        'done': false,
        'source': 'assessment_review'
      },
    ];
    expect(ReviewOutcomes.compare(history: history, plan: plan), isEmpty);
  });
}
