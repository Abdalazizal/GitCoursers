import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';

/// V6.206 regression: the home "daily focus goal" picker changed only
/// dailyGoalMinutes while saved settings already carried dailyGoalSeconds,
/// so normalization silently restored the old goal.
void main() {
  test('a minutes-only edit of a seconds-backed goal is kept', () {
    final saved = HomeHub.normalizeSettings(null);
    expect(saved['dailyGoalSeconds'], 3600);
    final edited =
        HomeHub.normalizeSettings({...saved, 'dailyGoalMinutes': 90});
    expect(edited['dailyGoalMinutes'], 90);
    expect(edited['dailyGoalSeconds'], 5400);
  });

  test('a consistent exact goal keeps its seconds precision', () {
    final exact = HomeHub.normalizeSettings(
        {'dailyGoalSeconds': 3630, 'dailyGoalMinutes': 61});
    expect(exact['dailyGoalSeconds'], 3630);
    expect(exact['dailyGoalMinutes'], 61);
  });

  test('an invalid minutes value never overrides a valid exact goal', () {
    final kept = HomeHub.normalizeSettings(
        {'dailyGoalSeconds': 1800, 'dailyGoalMinutes': 9999});
    expect(kept['dailyGoalSeconds'], 1800);
  });
}
