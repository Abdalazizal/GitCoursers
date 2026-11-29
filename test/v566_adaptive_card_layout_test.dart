import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('independent tablet and desktop spans are normalized and bounded', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_1',
      'title': 'اختبار',
      'body': '',
      'kind': 'note',
      'width': 'half',
      'tabletSpan': 2,
      'desktopSpan': 5,
    });
    expect(HomeDynamicCards.adaptiveUnits(card, 390), 6);
    expect(HomeDynamicCards.adaptiveUnits(card, 800), 2);
    expect(HomeDynamicCards.adaptiveUnits(card, 1280), 5);
    expect(
        HomeDynamicCards.normalizeCard(
            {...card, 'tabletSpan': 99})['tabletSpan'],
        3);
  });

  test('invalid cards do not reserve identifiers used by valid cards', () {
    final cards = HomeDynamicCards.normalize([
      {'id': 'dc_1', 'title': '', 'body': '', 'kind': 'note'},
      {'id': 'dc_1', 'title': 'صالحة', 'body': '', 'kind': 'note'},
    ]);
    expect(cards.length, 1);
    expect(cards.single['title'], 'صالحة');
  });

  test('legacy widths map to adaptive defaults', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_1',
      'title': 'قديمة',
      'body': '',
      'kind': 'note',
      'width': 'two_thirds',
    });
    expect(card['tabletSpan'], 4);
    expect(card['desktopSpan'], 4);
  });
  test('overnight schedule uses starting date for weekday and date limits', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_2',
      'title': 'مذاكرة ليلية',
      'body': '',
      'kind': 'note',
      'startHour': 22,
      'endHour': 2,
      'weekdays': [1],
      'firstDate': '2026-11-16',
      'lastDate': '2026-11-16',
    });
    expect(
        HomeDynamicCards.visibleForContext(card, DateTime(2026, 11, 17, 1),
            hasTasks: false, hasResults: false),
        isTrue);
    expect(
        HomeDynamicCards.visibleForContext(card, DateTime(2026, 11, 18, 1),
            hasTasks: false, hasResults: false),
        isFalse);
  });
}
