import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('component appearance is normalized and clamped', () {
    final items = HomeDynamicCards.components([
      {
        'type': 'heading',
        'content': 'Hello',
        'value': 0,
        'fontScale': 9,
        'customAccent': true,
        'accentColor': '#123ABC'
      },
      {
        'type': 'live_chart',
        'content': 'Live',
        'value': 0,
        'fontScale': -3,
        'accentColor': 'invalid'
      },
    ]);
    expect(items.length, 2);
    expect(items.first['fontScale'], 2.0);
    expect(items.first['accentColor'], '#123ABC');
    expect(items.last['fontScale'], 0.75);
    expect(items.last['accentColor'], '#FFFFFF');
    expect(items.last['customAccent'], false);
  });
  test('live chart template is recognized and preserved', () {
    final template = HomeDynamicCards.starterComponents('live_chart');
    expect(HomeDynamicCards.components(template).last['type'], 'live_chart');
  });
}
