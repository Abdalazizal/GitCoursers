import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_order.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_advanced.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  test('drag reorders exactly once without changing input', () {
    final original = ['day', 'focus', 'planner'];
    expect(HomeShortcutOrder.move(original, 'day', 'planner'),
        ['focus', 'planner', 'day']);
    expect(original, ['day', 'focus', 'planner']);
    expect(HomeShortcutOrder.move(original, 'unknown', 'day'), original);
    expect(HomeShortcutOrder.move(original, 'day', 'day'), original);
  });
  test('accessible arrow movement respects boundaries', () {
    final ids = ['day', 'focus', 'planner'];
    expect(
        HomeShortcutOrder.shift(ids, 'focus', -1), ['focus', 'day', 'planner']);
    expect(
        HomeShortcutOrder.shift(ids, 'focus', 1), ['day', 'planner', 'focus']);
    expect(HomeShortcutOrder.shift(ids, 'day', -1), ids);
    expect(HomeShortcutOrder.shift(ids, 'planner', 1), ids);
  });
  test('file backup content survives UTF8 round trip and excludes tracking',
      () {
    final known = HomeHub.shortcutIds.toSet();
    final source = HomeShortcutAdvanced.backup(settings: {
      'shortcuts': ['day', 'focus'],
      'shortcutLayout': 'grid3',
      'shortcutRules': [
        {
          'id': 'focus',
          'weekday': 1,
          'from': 480,
          'to': 720,
          'context': 'study'
        }
      ],
      'shortcutWorkflows': {
        'morning': ['day', 'focus']
      },
      'shortcutTracking': true,
      'shortcutUsage': [
        {'id': 'focus', 'at': '2026-11-19T08:00:00'}
      ],
    }, known: known);
    final restored = HomeShortcutAdvanced.restore(source, known);
    expect(restored['shortcutLayout'], 'grid3');
    expect((restored['shortcutRules'] as List).length, 1);
    expect((restored['shortcutWorkflows'] as Map)['morning'], ['day', 'focus']);
    expect(restored.containsKey('shortcutTracking'), false);
    expect(restored.containsKey('shortcutUsage'), false);
  });
  test('invalid and oversized backup cannot overwrite settings', () {
    final known = HomeHub.shortcutIds.toSet();
    expect(() => HomeShortcutAdvanced.restore('x' * 65537, known),
        throwsFormatException);
    expect(() => HomeShortcutAdvanced.restore('{"format":"unknown"}', known),
        throwsFormatException);
  });
}
