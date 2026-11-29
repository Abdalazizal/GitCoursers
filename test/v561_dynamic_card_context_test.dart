import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('invalid weekdays are filtered and duplicates removed', () {
    expect(HomeDynamicCards.normalizeWeekdays([1, 1, 0, 8, 7]), [1, 7]);
  });
  test('tasks context and weekday both enforced', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_1',
      'title': 'تجربة',
      'body': '',
      'kind': 'note',
      'context': 'tasks',
      'weekdays': [1],
      'startHour': 0,
      'endHour': 24,
    });
    final monday = DateTime(2026, 11, 16, 10);
    expect(
        HomeDynamicCards.visibleForContext(card, monday,
            hasTasks: true, hasResults: false),
        isTrue);
    expect(
        HomeDynamicCards.visibleForContext(card, monday,
            hasTasks: false, hasResults: false),
        isFalse);
    expect(
        HomeDynamicCards.visibleForContext(
            card, monday.add(const Duration(days: 1)),
            hasTasks: true, hasResults: false),
        isFalse);
  });
  test('overnight weekday refers to day on which window began', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_2',
      'title': 'ليلي',
      'body': '',
      'kind': 'note',
      'weekdays': [1],
      'startHour': 22,
      'endHour': 3,
    });
    expect(
        HomeDynamicCards.visibleForContext(card, DateTime(2026, 11, 17, 1),
            hasTasks: false, hasResults: false),
        isTrue);
  });
  test('component normalization rejects unsupported types', () {
    expect(
        HomeDynamicCards.components([
          {'type': 'script', 'content': 'x'},
          {'type': 'progress', 'content': 'ok', 'value': 150},
        ]).single['value'],
        100.0);
  });
}
