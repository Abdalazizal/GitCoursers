import 'dart:convert';
import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_advanced.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final known = HomeHub.shortcutIds.toSet();
  test('v2 backup round trip includes styles, profiles, contexts and rules',
      () {
    final source = HomeHub.normalizeSettings({
      'shortcuts': ['focus', 'summary'],
      'shortcutStyles': {
        'focus': {'label': 'تركيز', 'color': 'purple'}
      },
      'shortcutProfiles': {
        'دراسة': {
          'shortcuts': ['focus'],
          'styles': {}
        }
      },
      'shortcutContext': 'exams',
      'shortcutDensity': 'compact',
      'shortcutLayout': 'grid3',
      'shortcutSize': 'large',
      'shortcutTracking': true,
      'shortcutUsage': [
        {'id': 'focus', 'at': '2026-11-19T08:00:00'}
      ],
      'shortcutRules': [
        {'id': 'focus', 'weekday': 0, 'from': 480, 'to': 900, 'context': 'any'}
      ],
      'shortcutWorkflows': {
        'دراسة': ['focus', 'summary']
      },
    });
    final exported =
        HomeShortcutAdvanced.backup(settings: source, known: known);
    expect(jsonDecode(exported)['version'], 2);
    final restored = HomeShortcutAdvanced.restore(exported, known);
    expect(restored['shortcutStyles'], source['shortcutStyles']);
    expect(restored['shortcutProfiles'], source['shortcutProfiles']);
    expect(restored['shortcutContext'], 'exams');
    expect(restored['shortcutDensity'], 'compact');
    expect(restored.containsKey('shortcutUsage'), false);
    expect(restored.containsKey('shortcutTracking'), false);
  });
  test('legacy v1 backup remains importable without deleting existing styles',
      () {
    final old = jsonEncode({
      'format': 'smart_horizons_shortcuts_advanced',
      'version': 1,
      'shortcuts': ['focus'],
      'rules': [],
      'workflows': {},
      'layout': 'list',
      'size': 'small'
    });
    final parsed = HomeShortcutAdvanced.restore(old, known);
    expect(parsed['shortcuts'], ['focus']);
    expect(parsed.containsKey('shortcutStyles'), false);
  });
  test('invalid v2 backup missing profiles is rejected', () {
    expect(
        () => HomeShortcutAdvanced.restore(
            jsonEncode({
              'format': 'smart_horizons_shortcuts_advanced',
              'version': 2,
              'shortcuts': [],
              'rules': [],
              'workflows': {},
              'styles': {},
            }),
            known),
        throwsFormatException);
  });
}
