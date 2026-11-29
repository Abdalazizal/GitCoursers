import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_focus_reconciliation.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_enterprise_report.dart';

Map<String, dynamic> task(String id, {String title = 'درس'}) => {
      'id': id,
      'nodeId': 'lesson:$id',
      'title': title,
      'date': '2026-11-19',
      'minutes': 30,
      'durationSeconds': 1800,
      'done': false,
    };
Map<String, dynamic> session(String id, String? taskId, int seconds) => {
      'id': id,
      'title': 'تركيز',
      'taskId': taskId,
      'seconds': seconds,
      'endedAt': '2026-11-19T10:00:00',
    };
void main() {
  final day = DateTime(2026, 11, 19);
  test('only linked sessions count, duplicates cannot inflate time', () {
    final result = DayPlanFocusReconciliation.analyze([
      task('a')
    ], [
      session('s1', 'a', 900),
      session('s1', 'a', 900),
      session('s2', null, 200),
      session('s3', 'unknown', 300),
    ], day: day);
    expect(result['plannedSeconds'], 1800);
    expect(result['actualSeconds'], 900);
    expect(result['duplicateSessions'], 1);
    expect(result['unlinkedSessions'], 2);
  });
  test('duplicate task IDs are excluded from attribution', () {
    final result = DayPlanFocusReconciliation.analyze([
      task('a'),
      task('a'),
    ], [
      session('s', 'a', 400)
    ], day: day);
    expect(result['duplicateTaskIds'], 1);
    expect(result['actualSeconds'], 0);
  });
  test('CSV includes evidence and neutralizes spreadsheet formulas', () {
    final csv = DayPlanEnterpriseReport.csvWithFocus([
      task('a', title: '=SUM(1,1)'),
    ], [
      session('s', 'a', 42)
    ], day);
    expect(csv, contains('actualSeconds'));
    expect(csv, contains('42'));
    expect(csv, contains("'=SUM(1,1)"));
  });
  test('large data set reconciliation is deterministic', () {
    final tasks = List.generate(10000, (i) => task('t$i'));
    final sessions = List.generate(10000, (i) => session('s$i', 't$i', 30));
    final watch = Stopwatch()..start();
    final result =
        DayPlanFocusReconciliation.analyze(tasks, sessions, day: day);
    watch.stop();
    expect(result['total'], 10000);
    expect(result['actualSeconds'], 300000);
    // Diagnostic only: elapsed time depends on device and runtime.
    // ignore: avoid_print
    print(
        'V5.21 reconciliation 10k tasks + 10k sessions: ${watch.elapsedMilliseconds} ms');
  });
}
