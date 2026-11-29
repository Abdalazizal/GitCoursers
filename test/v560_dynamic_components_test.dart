import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('components reject unknown and oversized content', () {
    final values = HomeDynamicCards.components([
      {'type': 'text', 'content': 'مرحبا'},
      {'type': 'script', 'content': 'unsafe'},
      {'type': 'progress', 'content': 'تقدم', 'value': 145},
    ]);
    expect(values.length, 2);
    expect(values.last['value'], 100);
  });
  test('legacy cards migrate with safe layout defaults', () {
    final cards = HomeDynamicCards.normalize([
      {'id': 'dc_1', 'title': 'قديم', 'body': 'نص', 'kind': 'note'},
    ]);
    expect(cards.single['width'], 'full');
    expect(cards.single['components'], isEmpty);
    expect(cards.single['minHeight'], 120);
  });
  test('scheduled cards respect time including overnight', () {
    final card = HomeDynamicCards.normalize([
      {
        'id': 'dc_2',
        'title': 'ليل',
        'body': 'نص',
        'kind': 'note',
        'startHour': 22,
        'endHour': 5
      },
    ]).single;
    expect(
        HomeDynamicCards.visibleNow(card, DateTime(2026, 11, 19, 23)), isTrue);
    expect(
        HomeDynamicCards.visibleNow(card, DateTime(2026, 11, 19, 12)), isFalse);
  });
}
