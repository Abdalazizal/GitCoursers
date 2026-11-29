import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('accepts valid offline cards and preserves order', () {
    final cards = HomeDynamicCards.normalize([
      {'id': 'dc_1', 'title': ' أولى ', 'body': 'نص', 'kind': 'note'},
      {
        'id': 'dc_2',
        'title': 'ثانية',
        'body': '85%',
        'kind': 'metric',
        'visible': false
      },
    ]);
    expect(cards.length, 2);
    expect(cards.first['title'], 'أولى');
    expect(cards.last['visible'], false);
    expect(HomeDynamicCards.nextId(cards), 'dc_3');
  });
  test('rejects malformed, duplicate, and unknown types', () {
    final cards = HomeDynamicCards.normalize([
      {'id': 'dc_1', 'title': 'A', 'body': 'ok', 'kind': 'note'},
      {'id': 'dc_1', 'title': 'B', 'body': 'ok', 'kind': 'note'},
      {'id': 'invalid', 'title': 'C', 'body': 'ok', 'kind': 'note'},
      {'id': 'dc_3', 'title': 'D', 'body': 'ok', 'kind': 'javascript'},
    ]);
    expect(cards.length, 1);
  });
}
