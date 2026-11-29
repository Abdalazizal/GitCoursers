import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_slots.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('preferences survive normalization and reject invalid rest weekdays',
      () {
    final result = HomeHub.normalizeSettings({
      'recommendationOpeningHour': 6,
      'recommendationClosingHour': 23,
      'recommendationRestDays': [5, 5, 0, 8]
    });
    expect(result['recommendationOpeningHour'], 6);
    expect(result['recommendationClosingHour'], 23);
    expect(result['recommendationRestDays'], [5]);
  });
  test('rest days are excluded from proposed slots', () {
    final now = DateTime(2026, 11, 20, 7); // Friday
    final slots = HomeRecommendationSlots.suggest(
        tasks: [],
        now: now,
        durationSeconds: 1800,
        blockedWeekdays: {DateTime.friday},
        limit: 1);
    expect(slots.single.weekday, DateTime.saturday);
  });
  test('exact availability checks evening slots beyond 100 candidates', () {
    final now = DateTime(2026, 11, 19, 7);
    expect(
        HomeRecommendationSlots.isAvailable(
            at: DateTime(2026, 11, 19, 20, 30),
            now: now,
            durationSeconds: 1200,
            tasks: []),
        isTrue);
  });
  test('availability rejects a rest day', () {
    final now = DateTime(2026, 11, 19, 7);
    expect(
        HomeRecommendationSlots.isAvailable(
            at: DateTime(2026, 11, 19, 10),
            now: now,
            durationSeconds: 1200,
            tasks: [],
            blockedWeekdays: {DateTime.thursday}),
        isFalse);
  });
}
