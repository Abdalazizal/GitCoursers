import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('visual design channels are validated and clamped', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_1',
      'title': 'تجربة',
      'body': '',
      'kind': 'note',
      'gradientEndColor': 'not-a-color',
      'gradientStrength': 8,
      'gradientAngle': -40,
      'cornerRadius': 100,
      'shadowStrength': -2,
    });
    expect(card['gradientEndColor'], '#202C46');
    expect(card['gradientStrength'], 1.0);
    expect(card['gradientAngle'], 0.0);
    expect(card['cornerRadius'], 40.0);
    expect(card['shadowStrength'], 0.0);
  });

  test('legacy cards preserve safe visual defaults', () {
    final cards = HomeDynamicCards.normalize([
      {
        'id': 'dc_1',
        'title': 'قديمة',
        'body': 'نص',
        'kind': 'note',
      }
    ]);
    expect(cards, hasLength(1));
    expect(cards.first['gradientStrength'], 0.0);
    expect(cards.first['cornerRadius'], 16.0);
    expect(cards.first['shadowStrength'], 0.0);
  });

  test('badge component is accepted and invalid component rejected', () {
    final parts = HomeDynamicCards.components([
      {'type': 'badge', 'content': 'مهم', 'value': 0},
      {'type': 'script', 'content': 'bad', 'value': 0},
    ]);
    expect(parts, hasLength(1));
    expect(parts.single['type'], 'badge');
  });
}
