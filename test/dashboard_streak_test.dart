import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/dashboard_activity.dart';

Map<String, dynamic> done(DateTime at) => {
      'done': true,
      'completedAt': at.toIso8601String(),
    };

void main() {
  final now = DateTime(2026, 11, 16, 12);

  test('empty plan has no streak', () {
    expect(DashboardActivity.streakDays([], now: now), 0);
  });

  test('counts consecutive days ending today', () {
    final plan = [
      done(DateTime(2026, 11, 16, 8)),
      done(DateTime(2026, 11, 15, 9)),
      done(DateTime(2026, 11, 14, 21)),
    ];
    expect(DashboardActivity.streakDays(plan, now: now), 3);
  });

  test('a day with no completion today still keeps yesterday\'s streak', () {
    final plan = [
      done(DateTime(2026, 11, 15, 9)),
      done(DateTime(2026, 11, 14, 9)),
    ];
    expect(DashboardActivity.streakDays(plan, now: now), 2);
  });

  test('a gap stops the streak', () {
    final plan = [
      done(DateTime(2026, 11, 16, 8)),
      done(DateTime(2026, 11, 13, 8)),
    ];
    expect(DashboardActivity.streakDays(plan, now: now), 1);
  });

  test('unfinished and malformed rows are ignored', () {
    final plan = [
      {'done': false, 'completedAt': DateTime(2026, 11, 16).toIso8601String()},
      {'done': true, 'completedAt': 'not a date'},
    ];
    expect(DashboardActivity.streakDays(plan, now: now), 0);
  });
}
