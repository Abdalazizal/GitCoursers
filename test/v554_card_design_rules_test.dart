import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_card_visibility.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('card height is bounded and unknown IDs are ignored', () {
    final prefs = HomeHub.normalizeSettings({
      'cardMinHeights': {'welcome': 275, 'today': 900, 'unknown': 200},
    });
    final heights = prefs['cardMinHeights'] as Map;
    expect(heights['welcome'], 275.0);
    expect(heights.containsKey('today'), false);
    expect(heights.containsKey('unknown'), false);
  });

  test('date window controls card visibility', () {
    final rules = HomeCardVisibility.normalize({
      'today': {
        'enabled': true,
        'weekdays': [1, 2, 3, 4, 5, 6, 7],
        'startMinute': 480,
        'endMinute': 1080,
        'fromDate': '2026-11-01',
        'untilDate': '2026-11-30'
      },
    }, [
      'today'
    ]);
    expect(
        HomeCardVisibility.isVisible(
            rules, 'today', DateTime(2026, 11, 19, 12)),
        true);
    expect(
        HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 12, 1, 12)),
        false);
  });

  test('overnight rule carries into next weekday', () {
    final rules = HomeCardVisibility.normalize({
      'focus': {
        'enabled': true,
        'weekdays': [1],
        'startMinute': 1320,
        'endMinute': 120
      },
    }, [
      'focus'
    ]);
    expect(
        HomeCardVisibility.isVisible(
            rules, 'focus', DateTime(2026, 11, 16, 23)),
        true);
    expect(
        HomeCardVisibility.isVisible(rules, 'focus', DateTime(2026, 11, 17, 1)),
        true);
    expect(
        HomeCardVisibility.isVisible(rules, 'focus', DateTime(2026, 11, 17, 3)),
        false);
  });
}
