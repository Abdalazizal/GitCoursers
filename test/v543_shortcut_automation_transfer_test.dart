import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_automation.dart';
import 'package:smart_horizons_academy/core/home/home_shortcut_transfer.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

void main() {
  final known = HomeHub.shortcutIds.toSet();
  test('urgent unfinished task changes automatic suggestions', () {
    final now = DateTime(2026, 11, 19, 9);
    final suggested = HomeShortcutAutomation.suggest(
        now: now,
        context: 'automatic',
        tasks: [
          <String, dynamic>{'date': '2026-11-19', 'done': false}
        ],
        known: known);
    expect(suggested.first, 'day');
  });
  test('evening suggests study tools without side effects', () {
    final suggested = HomeShortcutAutomation.suggest(
        now: DateTime(2026, 11, 19, 20),
        context: 'automatic',
        tasks: [],
        known: known);
    expect(suggested.first, 'resume');
  });
  test('JSON transfer filters unknown destinations and duplicates', () {
    final data = HomeShortcutTransfer.export(
        shortcuts: ['learning', 'learning', 'fake'],
        styles: {},
        profiles: {},
        known: known);
    final parsed = HomeShortcutTransfer.parse(data, known);
    expect(parsed['shortcuts'], ['learning']);
  });
  test('JSON transfer rejects untrusted schema', () {
    expect(
        () => HomeShortcutTransfer.parse(
            '{"format":"other","version":1,"shortcuts":[],"styles":{},"profiles":{}}',
            known),
        throwsFormatException);
  });
  test('settings persist context and density through normalization', () {
    final settings = HomeHub.normalizeSettings(
        {'shortcutContext': 'exams', 'shortcutDensity': 'compact'});
    expect(settings['shortcutContext'], 'exams');
    expect(settings['shortcutDensity'], 'compact');
  });
}
