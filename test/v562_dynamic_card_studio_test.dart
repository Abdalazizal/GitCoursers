import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('visual style fields are validated and normalized', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_1',
      'title': 'تجربة',
      'body': 'نص',
      'kind': 'note',
      'padding': 1000,
      'opacity': -4,
      'alignment': 'invalid',
      'backgroundColor': 'javascript:bad',
      'foregroundColor': '#ff00aa',
    });
    expect(card['padding'], 40.0);
    expect(card['opacity'], 0.2);
    expect(card['alignment'], 'start');
    expect(card['backgroundColor'], '#202C46');
    expect(card['foregroundColor'], '#FF00AA');
  });
  test('templates create valid bounded component lists', () {
    for (final name in ['study', 'performance', 'notes']) {
      final components =
          HomeDynamicCards.components(HomeDynamicCards.starterComponents(name));
      expect(components, isNotEmpty);
      expect(components.length, lessThanOrEqualTo(24));
    }
  });
  test('legacy cards receive safe appearance defaults', () {
    final result = HomeDynamicCards.normalize([
      {
        'id': 'dc_1',
        'title': 'قديمة',
        'body': 'محتوى',
        'kind': 'note',
      }
    ]);
    expect(result, hasLength(1));
    expect(result.first['opacity'], 1.0);
    expect(result.first['padding'], 12.0);
  });
}
