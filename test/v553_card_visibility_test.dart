import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_card_visibility.dart';

void main() {
  test('weekly rule respects weekdays and minute precision', () {
    final rules = HomeCardVisibility.normalize({
      'today': {'enabled': true, 'weekdays': [1, 3], 'startMinute': 540, 'endMinute': 600},
    }, ['today']);
    expect(HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 23, 9, 30)), isTrue);
    expect(HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 23, 10)), isFalse);
    expect(HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 24, 9, 30)), isFalse);
  });
  test('invalid rules and unknown cards are rejected', () {
    final rules = HomeCardVisibility.normalize({
      'today': {'enabled': true, 'weekdays': [1], 'startMinute': 900, 'endMinute': 500},
      'unknown': {'enabled': true, 'weekdays': [1], 'startMinute': 400, 'endMinute': 500},
    }, ['today']);
    expect(rules, isEmpty);
    expect(HomeCardVisibility.isVisible(rules, 'today', DateTime(2026, 11, 23)), isTrue);
  });
}
