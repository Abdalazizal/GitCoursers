import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/spaced_review.dart';
import 'package:smart_horizons_academy/core/learning/review_policy.dart';
import 'package:smart_horizons_academy/core/storage/extended_backup_validation.dart';

void main() {
  final now = DateTime.utc(2026, 11, 15);

  test('user policy interval applies only to new grades', () {
    final slow = SpacedReview.grade(
        questionId: 'id:1',
        previous: null,
        rating: 2,
        now: now,
        intervalMultiplier: 2);
    final fast = SpacedReview.grade(
        questionId: 'id:1',
        previous: null,
        rating: 2,
        now: now,
        intervalMultiplier: .5);
    expect(slow['intervalDays'], 2);
    expect(fast['intervalDays'], 1);
    expect(DateTime.parse(slow['nextDue'] as String),
        now.add(const Duration(days: 2)));
    final reset = SpacedReview.grade(
        questionId: 'id:1',
        previous: slow,
        rating: 0,
        now: now,
        intervalMultiplier: 2);
    expect(reset['intervalDays'], 1);
    expect(slow['nextDue'], now.add(const Duration(days: 2)).toIso8601String());
  });

  test('policy is validated on every backup import', () {
    final config = ReviewPolicy.encode(1.5, now);
    expect(ReviewPolicy.multiplier([config]), 1.5);
    expect(ReviewPolicy.validate([config]), isEmpty);
    ExtendedBackupValidation.validate(ReviewPolicy.key, [config]);
    expect(
        ReviewPolicy.validate([
          {
            'id': 'review_policy',
            'multiplier': 4,
            'updatedAt': now.toIso8601String()
          }
        ]),
        isNotEmpty);
    expect(
        () => ExtendedBackupValidation.validate(
            ReviewPolicy.key, [config, config]),
        throwsFormatException);
    expect(() => ReviewPolicy.encode(double.nan, now), throwsArgumentError);
    expect(
        () => SpacedReview.grade(
            questionId: 'q',
            previous: null,
            rating: 2,
            now: now,
            intervalMultiplier: 2.5),
        throwsArgumentError);
  });
}
