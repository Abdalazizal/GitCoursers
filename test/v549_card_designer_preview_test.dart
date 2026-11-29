import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test('viewport preview uses saved responsive profile without mutating base',
      () {
    final prefs = <String, dynamic>{
      'layoutCards': ['welcome', 'today', 'focus'],
      'layoutDensity': 'comfortable',
      'layoutColumns': 0,
      'layoutGap': 12.0,
      'layoutProfiles': {
        'tablet': {
          'layoutCards': ['focus', 'today'],
          'layoutColumns': 2,
          'layoutGap': 18.0,
          'layoutDensity': 'compact'
        },
      },
    };
    final phone = HomeLayout.forWidth(prefs, 360);
    final tablet = HomeLayout.forWidth(prefs, 760);
    expect(phone['layoutCards'], ['welcome', 'today', 'focus']);
    expect(tablet['layoutCards'], ['focus', 'today']);
    expect(tablet['layoutColumns'], 2);
    expect(prefs['layoutCards'], ['welcome', 'today', 'focus']);
  });

  test('unknown and duplicate card identifiers are excluded', () {
    expect(HomeLayout.normalize(['today', 'today', 'not_a_card', 'focus']),
        ['today', 'focus']);
  });
}
