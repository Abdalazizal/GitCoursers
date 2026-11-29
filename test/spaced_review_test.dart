import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/spaced_review.dart';

void main() {
  final now = DateTime.utc(2026, 11, 12);
  test('new questions are due', () {
    expect(SpacedReview.isDue(null, now), isTrue);
  });
  test('forgotten questions are due next day', () {
    final result = SpacedReview.grade(
        questionId: 'q1', previous: null, rating: 0, now: now);
    expect(result['intervalDays'], 1);
    expect(SpacedReview.isDue(result, now), isFalse);
    expect(
        SpacedReview.isDue(result, now.add(const Duration(days: 1))), isTrue);
  });
  test('remembered questions increase interval', () {
    final first = SpacedReview.grade(
        questionId: 'q1', previous: null, rating: 2, now: now);
    final second = SpacedReview.grade(
        questionId: 'q1', previous: first, rating: 2, now: now);
    expect(first['intervalDays'], 1);
    expect(second['intervalDays'], 3);
  });
  test('difficult questions reset streak and schedule two days', () {
    final result = SpacedReview.grade(
        questionId: 'q1', previous: {'streak': 5}, rating: 1, now: now);
    expect(result['streak'], 1);
    expect(result['intervalDays'], 2);
  });
  test('invalid rating is rejected', () {
    expect(
        () => SpacedReview.grade(
            questionId: 'q1', previous: null, rating: 4, now: now),
        throwsArgumentError);
  });
}
