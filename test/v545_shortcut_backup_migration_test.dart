import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_advanced.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_transfer.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final known = HomeHub.shortcutIds.toSet();
  test('V5.43 clipboard backups migrate without overwriting new settings', () {
    final legacy = HomeShortcutTransfer.export(shortcuts: [
      'focus',
      'planner'
    ], styles: {
      'focus': {'label': 'تركيز'}
    }, profiles: <String, dynamic>{}, known: known);
    final migrated = HomeShortcutAdvanced.restore(legacy, known);
    expect(migrated['shortcuts'], ['focus', 'planner']);
    expect(migrated.containsKey('shortcutRules'), false);
    expect(migrated.containsKey('shortcutTracking'), false);
    final current = HomeHub.normalizeSettings({
      'shortcutRules': [
        {'id': 'focus', 'weekday': 0, 'from': 480, 'to': 720, 'context': 'any'}
      ],
      'shortcutTracking': true,
    });
    final combined = HomeHub.normalizeSettings({...current, ...migrated});
    expect((combined['shortcutRules'] as List).length, 1);
    expect(combined['shortcutTracking'], true);
  });

  test('unified backup restores schedules, workflows and layout', () {
    final backup = HomeShortcutAdvanced.backup(settings: {
      'shortcuts': ['focus', 'day'],
      'shortcutLayout': 'grid2',
      'shortcutSize': 'large',
      'shortcutRules': [
        {
          'id': 'focus',
          'weekday': 2,
          'from': 600,
          'to': 900,
          'context': 'study'
        }
      ],
      'shortcutWorkflows': {
        'routine': ['day', 'focus']
      },
      'shortcutTracking': true,
      'shortcutUsage': [
        {'id': 'focus', 'at': '2026-11-19T09:00:00'}
      ],
    }, known: known);
    final restored = HomeShortcutAdvanced.restore(backup, known);
    expect(restored['shortcutLayout'], 'grid2');
    expect((restored['shortcutRules'] as List).single['weekday'], 2);
    expect((restored['shortcutWorkflows'] as Map)['routine'], ['day', 'focus']);
    expect(restored.containsKey('shortcutTracking'), false);
    expect(restored.containsKey('shortcutUsage'), false);
  });
  test('malformed or foreign backup rejected', () {
    expect(() => HomeShortcutAdvanced.restore('not json', known),
        throwsFormatException);
    expect(
        () => HomeShortcutAdvanced.restore(
            '{"format":"other","version":2}', known),
        throwsFormatException);
  });
}
