import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_controls.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final now = DateTime.utc(2026, 11, 14, 9);
  final rows = <Map<String, dynamic>>[
    {'type': 'task', 'id': 't1', 'score': 90},
    {'type': 'lesson', 'id': 'l1', 'score': 70},
  ];
  test('dismissal lasts one day and never mutates a learning record', () {
    final stored = HomeRecommendationControls.dismiss([], rows.first, now);
    expect(stored.single['key'], 'task:t1');
    expect(HomeRecommendationControls.visible(rows, stored, now).length, 1);
    expect(
        HomeRecommendationControls.visible(
                rows, stored, now.add(const Duration(days: 2)))
            .length,
        2);
    expect(rows.first.containsKey('dismissed'), false);
  });
  test(
      'persisted settings preserve dismissals and reject malicious malformed entries',
      () {
    final stored = HomeRecommendationControls.dismiss([], rows.first, now);
    final prefs = HomeHub.normalizeSettings({
      'recommendationDismissals': [
        {'key': 'bad', 'until': 'never'},
        ...stored,
        ...stored,
      ]
    });
    final records = prefs['recommendationDismissals'] as List;
    expect(records.length, 1);
    expect(records.single['key'], 'task:t1');
    expect(
        HomeRecommendationControls.normalize([
          {'key': 'task:x', 'until': '2026-11-15T00:00:00'}
        ]),
        isEmpty,
        reason: 'UTC marker is required');
  });
  test('bound normalized preferences to 64 distinct valid entries', () {
    final many = [
      for (var i = 0; i < 100; i++)
        {'key': 'lesson:$i', 'until': '2026-12-01T00:00:00Z'}
    ];
    expect(HomeRecommendationControls.normalize(many).length, 64);
    expect(
        () => HomeRecommendationControls.dismiss([], rows.first, now, days: 31),
        throwsFormatException);
  });
}
