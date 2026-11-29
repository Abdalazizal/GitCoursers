import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test('presets and card visibility do not lose stable IDs', () {
    final initial = HomeLayout.normalize(null);
    // Custom card slots are opt-in and hidden from the default layout.
    final defaults = [
      ...HomeLayout.ids.where((id) => !HomeLayout.customIds.contains(id))
    ];
    expect(initial, defaults);
    final without = HomeLayout.setVisible(initial, 'focus', false);
    expect(without.contains('focus'), false);
    expect(
        HomeLayout.setVisible(without, 'focus', true).contains('focus'), true);
    expect(HomeLayout.normalize(['today', 'today', 'invalid']), ['today']);
    expect(HomeLayout.presets['خفيف']!.length, 4);
  });
  test('drag reorder operates on visible card list', () {
    final result = HomeLayout.reorder(['today', 'welcome', 'focus'], 0, 3);
    expect(result, ['welcome', 'focus', 'today']);
    expect(() => HomeLayout.reorder(['today'], 3, 0), throwsRangeError);
  });
  test('home settings migrate older data and validate card colors', () {
    final prefs = HomeHub.normalizeSettings({
      'dailyGoalMinutes': 60,
      'layoutCards': ['focus', 'today', 'focus', 'fake'],
      'cardColors': {
        'focus': 'abcdef',
        'today': 'not-a-color',
        'random': '112233'
      },
      'shortcuts': ['focus', 'coach', 'alerts', 'layout'],
    });
    // Legacy migration appends new tools, retaining the original leading order.
    expect(prefs['layoutCards'],
        ['focus', 'today', 'smart_day', 'goals', 'resume', 'quick_actions']);
    expect(prefs['cardColors'], {'focus': 'ABCDEF'});
    expect(prefs['shortcuts'], ['focus', 'coach', 'alerts', 'layout']);
    expect(HomeHub.normalizeSettings(null)['layoutCards'],
        [...HomeLayout.ids.where((id) => !HomeLayout.customIds.contains(id))]);
  });
}
