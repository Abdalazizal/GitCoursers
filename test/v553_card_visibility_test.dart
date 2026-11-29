import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_card_visibility.dart';

void main() {
  test('weekly rule respects weekdays and minute precision', () {
    final rules = HomeCardVisibility.normalize({
      'today': {
        'enabled': true,
        'weekdays': [1, 3],
        'startMinute': 540,
        'endMinute': 600
      },
    }, [
      'today'
    ]);
    expect(
        HomeCardVisibility.isVisible(
            rules, 'today', DateTime(2026, 11, 23, 9, 30)),
        isTrue);
    expect(
        HomeCardVisibility.isVisible(
            rules, 'today', DateTime(2026, 11, 23, 10)),
        isFalse);
    expect(
        HomeCardVisibility.isVisible(
            rules, 'today', DateTime(2026, 11, 24, 9, 30)),
        isFalse);
  });
  test('invalid rules and unknown cards are rejected', () {
    final rules = HomeCardVisibility.normalize({
      // start == end is empty; start > end is a valid overnight window.
      'today': {
        'enabled': true,
        'weekdays': [1],
        'startMinute': 500,
        'endMinute': 500
      },
      'unknown': {
        'enabled': true,
        'weekdays': [1],
        'startMinute': 400,
        'endMinute': 500
      },
    }, [
      'today'
    ]);
    expect(rules, isEmpty);
    expect(HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 23)),
        isTrue);
  });
  test('overnight windows belong to the day on which they begin', () {
    final rules = HomeCardVisibility.normalize({
      'today': {
        'enabled': true,
        'weekdays': [1],
        'startMinute': 22 * 60,
        'endMinute': 6 * 60
      },
    }, [
      'today'
    ]);
    expect(rules, hasLength(1));
    expect(
        HomeCardVisibility.isVisible(
            rules, 'today', DateTime(2026, 11, 23, 23)),
        isTrue); // Mon 23:00
    expect(
        HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 24, 5)),
        isTrue); // Tue 05:00
    expect(
        HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 24, 7)),
        isFalse); // Tue 07:00
    expect(
        HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 23, 5)),
        isFalse); // Mon 05:00
  });
}
