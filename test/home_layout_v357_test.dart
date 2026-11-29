import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('valid per-card widths and scales persist with safe normalization', () {
    final p = HomeHub.normalizeSettings({
      'cardWidth': {
        'today': 'half',
        'summary': 'full',
        'unknown': 'half',
        'focus': 'oversized'
      },
      'cardScale': {
        'today': 1.15,
        'summary': 0.4,
        'goals': 1.3,
        'unknown': 1.0
      },
      'layoutCards': ['today', 'goals'],
      'layoutSchemaVersion': 2,
    });
    expect((p['cardWidth'] as Map)['today'], 'half');
    expect((p['cardWidth'] as Map).containsKey('unknown'), false);
    expect((p['cardWidth'] as Map).containsKey('focus'), false);
    expect((p['cardScale'] as Map)['today'], closeTo(1.15, .001));
    expect((p['cardScale'] as Map).containsKey('summary'), false);
    expect((p['cardScale'] as Map)['goals'], 1.3);
    expect(p['layoutCards'], ['today', 'goals']);
  });
}
