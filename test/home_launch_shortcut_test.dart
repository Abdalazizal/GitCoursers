import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_launch_shortcut.dart';

void main() {
  test('launchable actions pass through unchanged', () {
    expect(HomeLaunchShortcut.validId('add_task'), 'add_task');
    expect(HomeLaunchShortcut.validId('search'), 'search');
    expect(HomeLaunchShortcut.validId('open_lesson'), 'open_lesson');
  });

  test('unknown, non-string and non-launchable values are refused', () {
    expect(HomeLaunchShortcut.validId('delete_everything'), isNull);
    expect(HomeLaunchShortcut.validId('layout'), isNull);
    expect(HomeLaunchShortcut.validId(null), isNull);
    expect(HomeLaunchShortcut.validId(7), isNull);
  });

  test('every launchable action is a known home shortcut', () {
    for (final id in HomeLaunchShortcut.allowed) {
      expect(HomeHub.shortcutIds.contains(id), isTrue, reason: id);
    }
  });
}
