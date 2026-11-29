import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/dashboard_shortcuts.dart';
import 'package:smart_horizons_academy/core/learning/today_agenda.dart';

Map<String, dynamic> session(String title, String startsAt,
        {int minutes = 30, bool done = false, String priority = 'normal'}) =>
    {
      'title': title,
      'startsAt': startsAt,
      'durationMinutes': minutes,
      'priority': priority,
      'done': done
    };

void main() {
  test(
      'today agenda keeps only valid unfinished sessions for today and flags overlaps',
      () {
    final now = DateTime(2026, 11, 16, 8);
    final rows = TodayAgenda.build([
      session('ج', '2026-11-16T12:00:00'),
      session('أ', '2026-11-16T10:00:00', minutes: 60),
      session('ب', '2026-11-16T10:30:00'),
      session('غد', '2026-11-17T09:00:00'),
      session('منجزة', '2026-11-16T07:00:00', done: true),
      session('خاطئة', '2026-11-16T09:00:00', priority: 'x'),
    ], now);
    expect(rows.map((r) => r['title']).toList(), ['أ', 'ب', 'ج']);
    expect(rows.map((r) => r['conflict']).toList(), [true, true, false]);
  });

  test(
      'shortcut order keeps saved order, drops unknown and duplicate ids, appends missing defaults',
      () {
    expect(DashboardShortcuts.order(const []),
        ['graph', 'insights', 'workspace', 'performance', 'progress']);
    expect(
        DashboardShortcuts.order([
          {'id': 'insights'},
          {'id': 'unknown'},
          {'id': 'insights'},
        ]),
        ['insights', 'graph', 'workspace', 'performance', 'progress']);
  });

  test('move swaps neighbours and leaves edges unchanged', () {
    const base = ['graph', 'insights', 'workspace'];
    expect(DashboardShortcuts.move(base, 'insights', -1),
        ['insights', 'graph', 'workspace']);
    expect(DashboardShortcuts.move(base, 'graph', -1), base);
    expect(DashboardShortcuts.move(base, 'workspace', 1), base);
    expect(DashboardShortcuts.encode(['insights', 'graph']), [
      {'id': 'insights', 'position': 0},
      {'id': 'graph', 'position': 1}
    ]);
  });
}
