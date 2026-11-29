import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_advanced.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final known = HomeHub.shortcutIds.toSet();
  test('usage disabled by default and records bounded events', () {
    expect(HomeHub.normalizeSettings({})['shortcutTracking'], false);
    final events =
        HomeShortcutAdvanced.record([], 'focus', DateTime(2026, 11, 19), known);
    expect(HomeShortcutAdvanced.counts(events, known)['focus'], 1);
    expect(
        HomeShortcutAdvanced.record(events, 'unknown', DateTime.now(), known)
            .length,
        1);
  });
  test('rules enforce weekday, minute interval, context', () {
    final rules = HomeShortcutAdvanced.rules([
      {'id': 'focus', 'weekday': 4, 'from': 480, 'to': 600, 'context': 'study'}
    ], known);
    expect(
        HomeShortcutAdvanced.active(
            raw: rules,
            now: DateTime(2026, 11, 19, 9),
            context: 'study',
            known: known),
        ['focus']);
    expect(
        HomeShortcutAdvanced.active(
            raw: rules,
            now: DateTime(2026, 11, 19, 10),
            context: 'study',
            known: known),
        isEmpty);
  });
  test('workflow rejects arbitrary code-like ids', () {
    final valid = HomeShortcutAdvanced.workflows({
      'study': ['focus', 'summary'],
      'bad': ['focus', 'run_command']
    }, known);
    expect(valid.keys, ['study']);
  });
  test('backup round-trip preserves safe configuration and excludes usage', () {
    final raw = HomeShortcutAdvanced.backup(settings: {
      'shortcuts': ['focus'],
      'shortcutLayout': 'grid3',
      'shortcutSize': 'large',
      'shortcutTracking': true,
      'shortcutUsage': [
        {'id': 'focus', 'at': '2026-11-19'}
      ],
      'shortcutRules': [
        {'id': 'focus', 'weekday': 0, 'from': 540, 'to': 600, 'context': 'any'}
      ],
      'shortcutWorkflows': {
        'study': ['focus', 'summary']
      },
    }, known: known);
    final parsed = HomeShortcutAdvanced.restore(raw, known);
    expect(parsed['shortcutLayout'], 'grid3');
    expect((parsed['shortcutRules'] as List).length, 1);
    expect(parsed.containsKey('shortcutUsage'), false);
    expect(() => HomeShortcutAdvanced.restore('{"format":"evil"}', known),
        throwsFormatException);
  });
}
