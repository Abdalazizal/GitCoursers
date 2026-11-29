import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/progress_tracking.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 't1', 'title': 'مسار أ', 'level': 2, 'parentId': ''},
    {'id': 't2', 'title': 'مسار ب', 'level': 2, 'parentId': ''},
    {'id': 'l1', 'title': 'درس 1', 'level': 5, 'parentId': 't1'},
    {'id': 'l2', 'title': 'درس 2', 'level': 5, 'parentId': 't1'},
    {'id': 'l3', 'title': 'درس 3', 'level': 5, 'parentId': 't2'},
  ];
  // Timestamps at 12:00 UTC keep each day unchanged in any timezone from UTC-12 to UTC+12.
  final progress = [
    {
      'id': 'l1',
      'status': 2,
      'updatedAt': '2026-11-12T12:00:00.000Z',
      'completedAt': '2026-11-12T12:00:00.000Z'
    },
    {'id': 'l3', 'status': 1, 'updatedAt': '2026-11-15T12:00:00.000Z'},
  ];
  final now = DateTime(2026, 11, 16, 12);

  List<String> ids(List<Map<String, dynamic>> rows) =>
      [for (final r in rows) r['id'] as String];

  test('lesson rows keep every lesson when no filter is set, with its state',
      () {
    final rows = ProgressTracking.lessonRows(nodes, progress, now: now);
    expect(ids(rows), ['l1', 'l2', 'l3']);
    expect([for (final r in rows) r['status']], [2, 0, 1]);
  });

  test('status filter separates completed and not started lessons', () {
    expect(
        ids(ProgressTracking.lessonRows(nodes, progress,
            status: 'done', now: now)),
        ['l1']);
    expect(
        ids(ProgressTracking.lessonRows(nodes, progress,
            status: 'notStarted', now: now)),
        ['l2']);
  });

  test('track filter uses the track title', () {
    expect(
        ids(ProgressTracking.lessonRows(nodes, progress,
            track: 'مسار أ', now: now)),
        ['l1', 'l2']);
  });

  test(
      'period filter keeps lessons updated within the window and drops lessons never updated',
      () {
    expect(ids(ProgressTracking.lessonRows(nodes, progress, days: 7, now: now)),
        ['l1', 'l3']);
    expect(ids(ProgressTracking.lessonRows(nodes, progress, days: 2, now: now)),
        ['l3']);
  });

  test(
      'lesson share is read from storage, defaults to 80, and only accepts 50 to 100 in steps of 10',
      () {
    expect(ProgressTracking.lessonSharePercent(const []), 80);
    expect(
        ProgressTracking.lessonSharePercent([
          {'lessonPercent': 60}
        ]),
        60);
    expect(
        ProgressTracking.lessonSharePercent([
          {'lessonPercent': 55}
        ]),
        80);
    expect(ProgressTracking.setLessonSharePercent(70), [
      {'lessonPercent': 70}
    ]);
    expect(() => ProgressTracking.setLessonSharePercent(40),
        throwsFormatException);
  });

  test('a 50% lesson share weights lessons and assessments equally', () {
    // Lessons: 1 of 2 = 50%. Assessments linked to t1: (100 + 60) / 2 = 80%. 0.5 * 50 + 0.5 * 80 = 65.
    final assessments = <Map<String, dynamic>>[
      {'percent': 100, 'grading': 'objective_auto', 'trackId': 't1'},
      {'percent': 60, 'grading': 'self_reported', 'trackId': 't1'},
    ];
    final t1 = ProgressTracking.summaries(nodes, progress,
            assessments: assessments, lessonShare: 0.5)
        .firstWhere((r) => r['track'] == 'مسار أ');
    expect(t1['percent'], 65);
  });
}
