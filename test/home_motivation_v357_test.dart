import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_motivation.dart';

void main() {
  test(
      'earned badges come from recorded events; future timestamps do not add active days',
      () {
    final now = DateTime(2026, 11, 13, 14);
    final badges = HomeMotivation.milestones(tasks: [
      for (var i = 0; i < 5; i++) {'id': '$i', 'done': true},
    ], progress: [
      {'status': 2}
    ], focus: [
      {'seconds': 3600, 'endedAt': '2026-11-13T12:00:00'},
      {'seconds': 120, 'endedAt': '2026-11-14T12:00:00'},
    ], now: now);
    final tasks = badges.firstWhere((e) => e['id'] == 'tasks_5');
    final focus = badges.firstWhere((e) => e['id'] == 'focus_60');
    final days = badges.firstWhere((e) => e['id'] == 'days_5');
    expect(tasks['earned'], true);
    expect(focus['earned'], true);
    expect(focus['current'], 60);
    expect(badges.firstWhere((e) => e['id'] == 'sessions_10')['current'], 1);
    expect(days['current'], 1);
    expect(days['earned'], false);
  });
}
