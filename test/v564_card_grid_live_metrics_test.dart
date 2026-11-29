import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_dynamic_cards.dart';

void main() {
  test('six-unit responsive widths are normalized', () {
    expect(HomeDynamicCards.widthUnits('third'), 1);
    expect(HomeDynamicCards.widthUnits('half'), 3);
    expect(HomeDynamicCards.widthUnits('two_thirds'), 4);
    expect(HomeDynamicCards.widthUnits('full'), 6);
    expect(HomeDynamicCards.widthUnits('unexpected'), 6);
  });
  test('approved local metric sources only', () {
    final parts = HomeDynamicCards.components([
      {'type': 'live_metric', 'content': 'مهامي', 'source': 'tasks_count'},
      {'type': 'live_metric', 'content': 'نتائجي', 'source': 'results_count'},
      {'type': 'live_metric', 'content': 'مرفوض', 'source': 'http://invalid'},
    ]);
    expect(parts.length, 3);
    expect(parts[2]['source'], 'tasks_count');
    expect(
        HomeDynamicCards.liveMetric(parts[0], tasksCount: 7, resultsCount: 3),
        '7');
    expect(
        HomeDynamicCards.liveMetric(parts[1], tasksCount: 7, resultsCount: 3),
        '3');
  });
  test('legacy cards remain valid with new width values', () {
    final card = HomeDynamicCards.normalizeCard({
      'id': 'dc_1',
      'title': 'بطاقة',
      'body': 'محتوى',
      'kind': 'note',
      'width': 'two_thirds',
      'components': [],
    });
    expect(card['width'], 'two_thirds');
    expect(
        HomeDynamicCards.normalizeCard({...card, 'width': 'invalid'})['width'],
        'full');
  });
}
