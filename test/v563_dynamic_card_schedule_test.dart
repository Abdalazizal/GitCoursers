import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  Map<String, dynamic> card({Map<String, dynamic> overrides = const {}}) =>
      HomeDynamicCards.normalizeCard({
        'id': 'dc_1',
        'title': 'جدول',
        'body': '',
        'kind': 'note',
        'visible': true,
        'startHour': 8,
        'startMinute': 30,
        'endHour': 10,
        'endMinute': 15,
        ...overrides,
      });

  test('minute-accurate schedule includes start, excludes end', () {
    final c = card();
    expect(
        HomeDynamicCards.visibleNow(c, DateTime(2026, 11, 19, 8, 29)), false);
    expect(HomeDynamicCards.visibleNow(c, DateTime(2026, 11, 19, 8, 30)), true);
    expect(
        HomeDynamicCards.visibleNow(c, DateTime(2026, 11, 19, 10, 15)), false);
  });

  test('overnight schedule respects previous weekday', () {
    final c = card(overrides: {
      'startHour': 22,
      'startMinute': 30,
      'endHour': 2,
      'endMinute': 15,
      'weekdays': [1],
    });
    expect(
        HomeDynamicCards.visibleForContext(c, DateTime(2026, 11, 17, 1),
            hasTasks: false, hasResults: false),
        true);
    expect(
        HomeDynamicCards.visibleForContext(c, DateTime(2026, 11, 18, 1),
            hasTasks: false, hasResults: false),
        false);
  });

  test('date limits and malformed dates', () {
    final c =
        card(overrides: {'firstDate': '2026-11-10', 'lastDate': '2026-11-20'});
    expect(HomeDynamicCards.inDateRange(c, DateTime(2026, 11, 9)), false);
    expect(HomeDynamicCards.inDateRange(c, DateTime(2026, 11, 20)), true);
    expect(HomeDynamicCards.inDateRange(c, DateTime(2026, 11, 21)), false);
    expect(card(overrides: {'firstDate': '2026-99-99'})['firstDate'], '');
  });

  test('invalid minutes normalized and automatic contrast defaults on', () {
    final c = card(overrides: {'startMinute': 61, 'endMinute': -2});
    expect(c['startMinute'], 0);
    expect(c['endMinute'], 0);
    expect(c['autoContrast'], true);
  });
}
