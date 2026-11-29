import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_layout.dart';

void main() {
  test('V3.64 home settings migrate without changing known visibility', () {
    final legacy = HomeHub.normalizeSettings({
      'layoutSchemaVersion': 2,
      'layoutCards': ['today', 'summary'],
      'dailyGoalMinutes': 90,
    });
    expect(legacy['layoutCards'], ['today', 'summary']);
    expect(legacy['dailyGoalMinutes'], 90);
    expect(legacy['layoutProfiles'], isEmpty);
  });

  test(
      'phone/tablet/desktop override only presentation, survive JSON round trip',
      () {
    final settings = HomeHub.normalizeSettings({
      'layoutSchemaVersion': 2,
      'layoutCards': ['welcome', 'summary', 'today'],
      'layoutProfiles': {
        'phone': {
          'layoutCards': ['today'],
          'layoutDensity': 'compact',
          'layoutColumns': 1,
          'layoutGap': 6
        },
        'desktop': {
          'layoutCards': ['summary', 'today'],
          'layoutDensity': 'airy',
          'layoutColumns': 2,
          'layoutGap': 20
        },
      },
    });
    final restored = HomeHub.normalizeSettings(
        Map<String, dynamic>.from(jsonDecode(jsonEncode(settings)) as Map));
    expect(HomeLayout.forWidth(restored, 390)['layoutCards'], ['today']);
    expect(HomeLayout.forWidth(restored, 850)['layoutCards'],
        ['welcome', 'summary', 'today']);
    expect(HomeLayout.forWidth(restored, 1250)['layoutCards'],
        ['summary', 'today']);
    expect(HomeLayout.forWidth(restored, 1250)['layoutColumns'], 2);
    expect(restored['layoutCards'], ['welcome', 'summary', 'today']);
    final saved = HomeLayout.snapshot(restored);
    expect((saved['layoutProfiles'] as Map).keys,
        containsAll(['phone', 'desktop']));
  });

  test('onReorderItem adjusted destinations work in both directions', () {
    final initial = ['welcome', 'today', 'summary', 'progress'];
    expect(HomeLayout.reorderAdjusted(initial, 0, 2),
        ['today', 'summary', 'welcome', 'progress']);
    expect(HomeLayout.reorderAdjusted(initial, 3, 1),
        ['welcome', 'progress', 'today', 'summary']);
    expect(() => HomeLayout.reorderAdjusted(initial, 1, 4), throwsRangeError);
    expect(initial, ['welcome', 'today', 'summary', 'progress']);
  });

  test('unsafe viewports and card IDs are discarded, hidden state respected',
      () {
    final profiles = HomeLayout.normalizeProfiles({
      'phone': {
        'layoutCards': ['today', 'unknown', 'today'],
        'layoutDensity': 'bad',
        'layoutColumns': 99,
        'layoutGap': -3
      },
      'laptop': {
        'layoutCards': ['welcome']
      },
    });
    final phone = profiles['phone'] as Map;
    expect(phone['layoutCards'], ['today']);
    expect(phone['layoutColumns'], 0);
    expect(phone['layoutDensity'], 'comfortable');
    expect(phone['layoutGap'], 12.0);
    expect(profiles.containsKey('laptop'), false);
    expect(HomeLayout.reorder(['welcome', 'today', 'summary'], 0, 3),
        ['today', 'summary', 'welcome']);
  });
}
