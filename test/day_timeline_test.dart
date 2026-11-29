import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/day_timeline.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';

Map<String, dynamic> session(String id, DateTime start,
        {int minutes = 60, bool done = false}) =>
    {
      'id': id,
      'title': 'جلسة $id',
      'startsAt': start.toIso8601String(),
      'durationMinutes': minutes,
      'priority': 'normal',
      if (done) 'done': true,
    };

void main() {
  final today = DateTime(2026, 11, 16);
  final morning = DateTime(2026, 11, 16, 10);

  test('moving a session by steps shifts it 15 minutes per step', () {
    final next = DayTimeline.moveSession(
        [session('s1', morning)], {'id': 's1'}, 2, DateTime(2026, 11, 16, 8));
    expect(StudyPlanner.parseTime(next.first['startsAt'])!.toLocal(),
        DateTime(2026, 11, 16, 10, 30));
  });

  test('the original list is not changed by a move', () {
    final sessions = [session('s1', morning)];
    DayTimeline.moveSession(
        sessions, {'id': 's1'}, 1, DateTime(2026, 11, 16, 8));
    expect(sessions.first['startsAt'], morning.toIso8601String());
  });

  test('a move cannot cross into another day', () {
    final midnight = DateTime(2026, 11, 16, 0);
    expect(
        () => DayTimeline.moveSession([session('s1', midnight)], {'id': 's1'},
            -1, DateTime(2026, 11, 15, 20)),
        throwsFormatException);
  });

  test('a move cannot put a session into the past', () {
    expect(
        () => DayTimeline.moveSession([session('s1', morning)], {'id': 's1'},
            -1, DateTime(2026, 11, 16, 10)),
        throwsFormatException);
  });

  test('zero steps, an unknown id, and an invalid session are refused', () {
    final sessions = [session('s1', morning)];
    expect(() => DayTimeline.moveSession(sessions, {'id': 's1'}, 0, today),
        throwsFormatException);
    expect(() => DayTimeline.moveSession(sessions, {'id': 'ghost'}, 1, today),
        throwsFormatException);
    final broken = [
      {
        'id': 'x',
        'title': '',
        'startsAt': morning.toIso8601String(),
        'durationMinutes': 60,
        'priority': 'normal'
      }
    ];
    expect(() => DayTimeline.moveSession(broken, {'id': 'x'}, 1, today),
        throwsFormatException);
  });

  test(
      'overlap is flagged on the session that clashes, and done sessions do not clash',
      () {
    final sessions = [
      session('s1', DateTime(2026, 11, 16, 10), minutes: 60),
      session('s2', DateTime(2026, 11, 16, 10, 30), minutes: 30),
      session('s3', DateTime(2026, 11, 16, 13)),
    ];
    expect(DayTimeline.overlaps(sessions, 's1'), isTrue);
    expect(DayTimeline.overlaps(sessions, 's3'), isFalse);

    final withDone = [
      session('s1', DateTime(2026, 11, 16, 10), minutes: 60),
      session('s2', DateTime(2026, 11, 16, 10, 30), minutes: 30, done: true),
    ];
    expect(DayTimeline.overlaps(withDone, 's1'), isFalse);
  });

  test(
      'planned task minutes are compared with focus minutes recorded today only',
      () {
    final tasks = [
      {'id': 't1', 'title': 'مراجعة', 'date': '2026-11-16', 'minutes': 50},
      {'id': 't2', 'title': 'قديمة', 'date': '2026-11-15', 'minutes': 30},
    ];
    final focus = [
      {
        'taskId': 't1',
        'seconds': 1500,
        'endedAt': DateTime(2026, 11, 16, 9).toUtc().toIso8601String()
      },
      {
        'taskId': 't1',
        'seconds': 1500,
        'endedAt': DateTime(2026, 11, 16, 11).toUtc().toIso8601String()
      },
      {
        'taskId': 't1',
        'seconds': 600,
        'endedAt': DateTime(2026, 11, 15, 20).toUtc().toIso8601String()
      },
    ];
    final rows =
        DayTimeline.taskTimes(tasks, focus, DateTime(2026, 11, 16, 15));
    expect(rows.length, 1);
    expect(rows.single['plannedMinutes'], 50);
    expect(rows.single['actualMinutes'], 50);
    expect((rows.single['sources'] as List).length, 2);
  });

  test(
      'a legacy session without an id is matched by start time and title, and gets an id when moved',
      () {
    final legacy = {
      'title': 'جلسة قديمة',
      'startsAt': morning.toIso8601String(),
      'durationMinutes': 45,
      'priority': 'low'
    };
    final next = DayTimeline.moveSession(
        [legacy],
        {'title': 'جلسة قديمة', 'startsAt': morning.toIso8601String()},
        1,
        DateTime(2026, 11, 16, 8));
    expect(StudyPlanner.parseTime(next.first['startsAt'])!.toLocal(),
        DateTime(2026, 11, 16, 10, 15));
    expect((next.first['id'] as String).isNotEmpty, isTrue);
  });

  test(
      'a legacy session matching two identical entries is refused as ambiguous',
      () {
    final twin = {
      'title': 'نفسها',
      'startsAt': morning.toIso8601String(),
      'durationMinutes': 45,
      'priority': 'low'
    };
    expect(
        () => DayTimeline.moveSession(
            [twin, Map<String, dynamic>.from(twin)],
            {'title': 'نفسها', 'startsAt': morning.toIso8601String()},
            1,
            DateTime(2026, 11, 16, 8)),
        throwsFormatException);
  });

  test(
      'on an exam day high-priority sessions come first, keeping time order inside each group',
      () {
    final ordered = DayTimeline.prioritizeForExam([
      {'id': 'a', 'priority': 'normal'},
      {'id': 'b', 'priority': 'high'},
      {'id': 'c', 'priority': 'low'},
      {'id': 'd', 'priority': 'high'},
    ]);
    expect(ordered.map((s) => s['id']).toList(), ['b', 'd', 'a', 'c']);
  });
}
