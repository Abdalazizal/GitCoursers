import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_recovery.dart';
import 'package:smart_horizons_academy/core/home/home_decisions.dart';
import 'package:smart_horizons_academy/core/home/home_hub.dart';
import 'package:smart_horizons_academy/core/home/home_event_log.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';

void main() {
  final today = DateTime(2026, 11, 18);
  Map<String, dynamic> task(String id, String date, int seconds) => {
        'id': id,
        'title': id,
        'date': date,
        'minutes': StudyDuration.roundedMinutes(seconds),
        'durationSeconds': seconds,
        'done': false,
      };

  test('daily summary rounds only once after aggregating short tasks', () {
    final stats = HomeHub.dailyStats([
      task('a', '2026-11-18', 35),
      task('b', '2026-11-18', 35),
    ], today);
    expect(stats['plannedSeconds'], 70);
    expect(stats['plannedMinutes'], 2);
  });

  test('capacity compares exact seconds rather than rounded per-task minutes',
      () {
    final result = HomeDecisions.capacity(tasks: [
      task('a', '2026-11-18', 1801),
      task('b', '2026-11-18', 1799),
    ], dailyMinutes: 60, now: today, horizonDays: 1);
    expect(result['requiredSeconds'], 3600);
    expect(result['requiredMinutes'], 60);
    expect(result['overloaded'], false);
  });

  test('recovery keeps second precision and original task untouched', () {
    final original = [task('a', '2026-11-17', 75)];
    final result =
        HomeRecovery.proposal(tasks: original, now: today, dailyMinutes: 15);
    expect(result['assigned'], 1);
    expect((result['movements'] as List).single['durationSeconds'], 75);
    expect((result['remainingSlotsSeconds'] as List).first, 825);
    expect(original.single['date'], '2026-11-17');
    expect((result['plan'] as List).single['durationSeconds'], 75);
  });

  test('event log detects seconds-only edits invisible to legacy minutes', () {
    final before = task('a', '2026-11-18', 61);
    final after = task('a', '2026-11-18', 62);
    final events = HomeEventLog.forPlanChange(
        previous: [before], updated: [after], existing: [], now: today);
    expect(events.map((e) => e['kind']), contains('edited'));
  });

  test('quick tasks store canonical seconds alongside legacy minutes', () {
    final result = HomeHub.createQuickTask([], 'Task', today, 5, id: 'quick');
    expect(result.single['durationSeconds'], 300);
  });
}
