import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test('advanced per-card styles, corners and columns survive saved layouts',
      () {
    final prefs = HomeHub.normalizeSettings({
      'layoutCards': ['welcome', 'today', 'summary'],
      'layoutDensity': 'ultra',
      'layoutColumns': 3,
      'cardStyles': {'welcome': 'tinted', 'not_a_card': 'soft'},
      'cardCorners': {'today': 26, 'summary': -8},
    });
    expect(prefs['layoutDensity'], 'ultra');
    expect(prefs['layoutColumns'], 3);
    expect((prefs['cardStyles'] as Map).length, 1);
    expect((prefs['cardCorners'] as Map)['today'], 26);
    expect((prefs['cardCorners'] as Map).containsKey('summary'), false);
    final copy = HomeLayout.snapshot(prefs);
    expect(copy['cardStyles'], {'welcome': 'tinted'});
    expect(copy['cardCorners'], {'today': 26});
  });
  test('invalid user options are safely replaced with defaults', () {
    final prefs = HomeHub.normalizeSettings({
      'layoutDensity': 'impossible',
      'layoutColumns': 30,
      'cardStyles': {'today': 'illegal'},
      'cardCorners': {'today': 100},
    });
    expect(prefs['layoutDensity'], 'comfortable');
    expect(prefs['layoutColumns'], 0);
    expect(prefs['cardStyles'], isEmpty);
    expect(prefs['cardCorners'], isEmpty);
  });
}
