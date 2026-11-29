import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test('saved custom designs survive normalization and discard unknown IDs',
      () {
    final raw = {
      'savedLayouts': {
        'خاصتي': {
          'layoutCards': ['today', 'goals', 'invalid'],
          'layoutDensity': 'compact',
          'cardColors': {'today': '123abc', 'unknown': 'ffffff'},
          'cardWidth': {'today': 'half', 'goals': 'strange'},
          'cardScale': {'goals': 1.2, 'today': 10},
        },
      }
    };
    final normalized = HomeHub.normalizeSettings(raw);
    final saved = (normalized['savedLayouts'] as Map)['خاصتي'] as Map;
    expect(saved['layoutCards'], ['today', 'goals']);
    expect((saved['cardColors'] as Map)['today'], '123ABC');
    expect((saved['cardColors'] as Map).containsKey('unknown'), false);
    expect((saved['cardWidth'] as Map)['today'], 'half');
    expect((saved['cardScale'] as Map).containsKey('today'), false);
    expect(HomeLayout.snapshot(normalized)['layoutCards'], isNotEmpty);
  });
}
