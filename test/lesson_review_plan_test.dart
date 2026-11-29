import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/lesson_review_plan.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';

void main() {
  final recommendations = [
    {'nodeId': 'a', 'title': 'Algebra', 'missedCount': 3},
    {'nodeId': 'b', 'title': 'Physics', 'missedCount': 1},
  ];

  test('adds review tasks without deleting an existing plan', () {
    final existing = [
      {
        'id': 'old',
        'nodeId': 'a',
        'title': 'Existing',
        'date': '2026-11-13',
        'minutes': 30,
        'done': true
      },
    ];
    final result = LessonReviewPlan.merge(
        existing: existing,
        recommendations: recommendations,
        start: DateTime(2026, 11, 14));
    expect(result.length, 2);
    expect(result.first['done'], true);
    expect(result.last['nodeId'], 'b');
    expect(StudyPlan.validate(result), isEmpty);
    expect(
        LessonReviewPlan.merge(
                existing: result,
                recommendations: recommendations,
                start: DateTime(2026, 11, 14))
            .length,
        2);
  });

  test('respects daily capacity and skips invalid suggestions', () {
    final result = LessonReviewPlan.merge(existing: [], recommendations: [
      {'nodeId': '', 'title': 'invalid', 'missedCount': 2},
      ...recommendations,
    ], start: DateTime(2026, 11, 14), days: 1, dailyMinutes: 30);
    expect(result.length, 1);
    expect(result.first['nodeId'], 'a');
  });

  test('rejects unsafe plan settings', () {
    expect(
        () => LessonReviewPlan.merge(
            existing: [],
            recommendations: recommendations,
            start: DateTime(2026),
            days: 0),
        throwsFormatException);
  });
}
