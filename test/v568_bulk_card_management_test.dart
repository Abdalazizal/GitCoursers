import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  final sample = [
    {
      'id': 'dc_1',
      'title': 'دراسة',
      'body': 'مراجعة',
      'kind': 'note',
      'visible': true,
      'components': [
        {'type': 'text', 'content': 'الرياضيات'}
      ]
    },
    {
      'id': 'dc_2',
      'title': 'متابعة',
      'body': 'نتائج',
      'kind': 'metric',
      'visible': false
    },
  ];
  test('bulk visibility retains identity and component content', () {
    final hidden = HomeDynamicCards.setAllVisibility(sample, false);
    expect(hidden.every((card) => card['visible'] == false), isTrue);
    expect(hidden.first['id'], 'dc_1');
    expect(
        HomeDynamicCards.components(hidden.first['components'])
            .first['content'],
        'الرياضيات');
    expect(
        HomeDynamicCards.setAllVisibility(hidden, true)
            .every((card) => card['visible'] == true),
        isTrue);
  });
  test('responsive presets apply across the entire collection', () {
    final compact = HomeDynamicCards.applyDevicePreset(sample, 'compact');
    expect(
        compact.every(
            (card) => card['tabletSpan'] == 3 && card['desktopSpan'] == 2),
        isTrue);
    final comfortable =
        HomeDynamicCards.applyDevicePreset(compact, 'comfortable');
    expect(comfortable.every((card) => card['desktopSpan'] == 6), isTrue);
    expect(
        HomeDynamicCards.applyDevicePreset(compact, 'invalid')
            .first['desktopSpan'],
        2);
  });
  test('search matches titles, body and components with visibility filter', () {
    expect(HomeDynamicCards.searchCards(sample, 'الرياضيات').length, 1);
    expect(
        HomeDynamicCards.searchCards(sample, 'نتائج', visibility: 'hidden')
            .length,
        1);
    expect(
        HomeDynamicCards.searchCards(sample, '', visibility: 'visible').length,
        1);
    expect(HomeDynamicCards.searchCards(sample, 'لا يوجد'), isEmpty);
  });
}
