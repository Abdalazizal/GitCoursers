import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('chart parsing limits bars, labels and percentages', () {
    final bars =
        HomeDynamicCards.chartBars('رياضيات: 75\nعلوم: 120\nخطأ\nلغة: -5');
    expect(bars.length, 3);
    expect(bars[0]['value'], 75.0);
    expect(bars[1]['value'], 100.0);
    expect(bars[2]['value'], 0.0);
    expect(
        HomeDynamicCards.chartBars(List.filled(20, 'a: 10').join('\n')).length,
        8);
  });
  test('gradient contrast checks both endpoints', () {
    expect(
        HomeDynamicCards.needsContrastCorrection(
            startLuminance: 0,
            endLuminance: 1,
            foregroundLuminance: 1,
            gradientEnabled: true),
        isTrue);
    expect(
        HomeDynamicCards.needsContrastCorrection(
            startLuminance: 0,
            endLuminance: 0,
            foregroundLuminance: 1,
            gradientEnabled: true),
        isFalse);
  });
  test('new component types are normalized safely', () {
    final components = HomeDynamicCards.components([
      {'type': 'bar_chart', 'content': 'Math: 90'},
      {'type': 'heading', 'content': 'Summary'},
      {'type': 'spacer', 'content': ''},
      {'type': 'action', 'content': 'Copy'},
      {'type': 'script', 'content': 'unsafe'},
    ]);
    expect(components.length, 4);
  });
}
