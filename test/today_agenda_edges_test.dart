import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/today_agenda.dart';

/// Section 01 item 04 (خطة اليوم): boundary values checked by hand.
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
  final now = DateTime(2026, 11, 16, 8);

  test(
      'a session starting exactly at midnight belongs to today; one at the next midnight does not',
      () {
    final rows = TodayAgenda.build([
      session('قبل', '2026-11-15T23:59:00'),
      session('منتصف', '2026-11-16T00:00:00'),
      session('آخر', '2026-11-16T23:59:00'),
      session('بعد', '2026-11-17T00:00:00'),
    ], now);
    expect(rows.map((r) => r['title']).toList(), ['منتصف', 'آخر']);
    expect(rows.map((r) => r['conflict']).toList(), [false, false]);
  });

  // V4.45 removed the old 5-minute floor: legacy minute records are valid
  // from 1 to 480 minutes (exact records from 1 to 28800 seconds).
  test('duration bounds are 1 to 480 minutes inclusive', () {
    final rows = TodayAgenda.build([
      session('صفر', '2026-11-16T08:30:00', minutes: 0),
      session('دقيقة', '2026-11-16T09:00:00', minutes: 1),
      session('أربع', '2026-11-16T09:30:00', minutes: 4),
      session('ثمانمئة', '2026-11-16T12:00:00', minutes: 480),
      session('مرفوضة', '2026-11-16T21:00:00', minutes: 481),
    ], now);
    expect(rows.map((r) => r['title']).toList(), ['دقيقة', 'أربع', 'ثمانمئة']);
  });

  test(
      'back-to-back sessions do not overlap when one ends exactly as the next starts',
      () {
    final rows = TodayAgenda.build([
      session('أ', '2026-11-16T10:00:00', minutes: 60),
      session('ب', '2026-11-16T11:00:00', minutes: 30),
    ], now);
    expect(rows.map((r) => r['title']).toList(), ['أ', 'ب']);
    expect(rows.map((r) => r['conflict']).toList(), [false, false]);
  });

  test('a completed session never causes a conflict and is not listed', () {
    final rows = TodayAgenda.build([
      session('أ', '2026-11-16T10:00:00', minutes: 60),
      session('منجزة', '2026-11-16T10:30:00', done: true),
      session('ب', '2026-11-16T10:45:00'),
    ], now);
    expect(rows.map((r) => r['title']).toList(), ['أ', 'ب']);
    expect(rows.map((r) => r['conflict']).toList(), [true, true]);
  });
}
