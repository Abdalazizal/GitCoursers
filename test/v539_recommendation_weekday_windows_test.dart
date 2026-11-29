import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/recommendation_study_windows.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_slots.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('rejects invalid weekday windows and preserves valid minutes', () {
    final windows = RecommendationStudyWindows.normalize({
      '1': {'start': 8 * 60 + 15, 'end': 10 * 60 + 45},
      '2': {'start': 800, 'end': 600},
      '8': {'start': 1, 'end': 5},
    });
    expect(windows.keys.toList(), ['1']);
    // Canonical form since multi-period days: {'periods': [{start, end}]}.
    expect(windows['1'], {
      'periods': [
        {'start': 495, 'end': 645}
      ]
    });
    expect(
        HomeHub.normalizeSettings({'recommendationWeekdayWindows': windows})[
            'recommendationWeekdayWindows'],
        windows);
  });

  test('suggestions honor Monday minute-precision window', () {
    final now = DateTime(2026, 11, 16, 7);
    final options = HomeRecommendationSlots.suggest(
        tasks: [],
        now: now,
        durationSeconds: 30 * 60,
        days: 1,
        weekdayWindows: {
          '1': {'start': 9 * 60 + 15, 'end': 10 * 60 + 15}
        },
        stepMinutes: 15,
        limit: 20);
    expect(
        options.map((d) => d.hour * 60 + d.minute).toList(), [555, 570, 585]);
    expect(
        HomeRecommendationSlots.isAvailable(
            at: DateTime(2026, 11, 16, 9, 45),
            now: now,
            durationSeconds: 30 * 60,
            tasks: [],
            weekdayWindows: {
              '1': {'start': 555, 'end': 615}
            }),
        isTrue);
    expect(
        HomeRecommendationSlots.isAvailable(
            at: DateTime(2026, 11, 16, 10, 0),
            now: now,
            durationSeconds: 30 * 60,
            tasks: [],
            weekdayWindows: {
              '1': {'start': 555, 'end': 615}
            }),
        isFalse);
  });
}
