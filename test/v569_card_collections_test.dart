import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  Map<String, dynamic> card(String id,
          {bool locked = false, String group = ''}) =>
      {
        'id': id,
        'title': 'بطاقة',
        'body': '',
        'kind': 'note',
        'locked': locked,
        'group': group,
        'visible': true,
      };
  test('groups normalize and remain distinct', () {
    final cards = HomeDynamicCards.normalize([
      card('dc_1', group: ' دراسة '),
      card('dc_2', group: 'عمل'),
      card('dc_3', group: 'دراسة'),
    ]);
    expect(HomeDynamicCards.groups(cards), ['دراسة', 'عمل']);
    expect(HomeDynamicCards.searchCards(cards, '', group: 'دراسة').length, 2);
  });
  test('locked cards resist bulk visibility and layout changes', () {
    final cards = [card('dc_1', locked: true), card('dc_2')];
    final hidden = HomeDynamicCards.setAllVisibility(cards, false);
    expect(hidden.first['visible'], true);
    expect(hidden.last['visible'], false);
    final compact = HomeDynamicCards.applyDevicePreset(cards, 'compact');
    expect(compact.first['desktopSpan'], 6);
    expect(compact.last['desktopSpan'], 2);
  });
  test('favorite filter and group changes preserve locked cards', () {
    final cards = [card('dc_1', locked: true), card('dc_2')];
    final moved = HomeDynamicCards.updateGroup(cards, 'فريق');
    expect(moved.first['group'], '');
    expect(moved.last['group'], 'فريق');
    moved.last['favorite'] = true;
    expect(
        HomeDynamicCards.searchCards(moved, '', visibility: 'favorite').length,
        1);
  });
  test('reject control characters and oversized group names', () {
    expect(HomeDynamicCards.normalizeGroup('a\nb'), '');
    expect(HomeDynamicCards.normalizeGroup('a' * 33), '');
  });
}
