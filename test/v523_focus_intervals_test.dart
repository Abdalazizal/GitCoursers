import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_focus.dart';
import 'package:smart_horizons_academy/core/learning/day_plan_focus_reconciliation.dart';

void main() {
  test('checkpoint pause and resume preserve only foreground intervals', () {
    final start = DateTime.utc(2026, 11, 18, 23, 59, 30);
    final original = <String, dynamic>{
      'id': 's',
      'title': 'درس',
      'taskId': 'a',
      'seconds': 0,
      'startedAt': start.toIso8601String(),
      'intervals': <Map<String, dynamic>>[],
    };
    final checkpoint =
        HomeFocus.checkpoint(original, start.add(const Duration(seconds: 15)));
    final paused =
        HomeFocus.paused(checkpoint, start.add(const Duration(seconds: 45)));
    expect(paused['seconds'], 45);
    expect(HomeFocus.intervals(paused).length, 2);
    expect(HomeFocus.validateIntervals(paused), isEmpty);
    final resumed = {
      ...paused,
      'startedAt': start.add(const Duration(minutes: 10)).toIso8601String()
    };
    final finished = HomeFocus.finish(
        resumed, start.add(const Duration(minutes: 10, seconds: 15)));
    expect(finished['seconds'], 60);
    expect(HomeFocus.intervals(finished).length, 3);
  });

  test('midnight focus seconds are allocated to their actual local days', () {
    final start = DateTime(2026, 11, 18, 23, 59, 30);
    final end = DateTime(2026, 11, 19, 0, 0, 30);
    final session = <String, dynamic>{
      'id': 's',
      'title': 'تركيز',
      'taskId': 'a',
      'seconds': 60,
      'endedAt': end.toUtc().toIso8601String(),
      'intervals': [
        {
          'start': start.toUtc().toIso8601String(),
          'end': end.toUtc().toIso8601String()
        }
      ],
    };
    List<Map<String, dynamic>> plan(DateTime date) => [
          {
            'id': 'a',
            'title': 'درس',
            'date':
                '${date.year}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}',
            'minutes': 1,
            'durationSeconds': 60,
            'done': false,
          }
        ];
    final day18 = DateTime(2026, 11, 18);
    final day19 = DateTime(2026, 11, 19);
    final now = DateTime(2026, 11, 20);
    expect(
        DayPlanFocusReconciliation.analyze(plan(day18), [session],
            day: day18, referenceNow: now)['actualSeconds'],
        30);
    expect(
        DayPlanFocusReconciliation.analyze(plan(day19), [session],
            day: day19, referenceNow: now)['actualSeconds'],
        30);
  });

  test('invalid overlapping intervals cannot be attributed', () {
    final day = DateTime(2026, 11, 19);
    final session = <String, dynamic>{
      'id': 's',
      'title': 'تركيز',
      'taskId': 'a',
      'seconds': 30,
      'endedAt': '2026-11-19T10:00:30',
      'intervals': [
        {'start': '2026-11-19T10:00:00', 'end': '2026-11-19T10:00:20'},
        {'start': '2026-11-19T10:00:10', 'end': '2026-11-19T10:00:30'},
      ]
    };
    final result = DayPlanFocusReconciliation.analyze([
      {
        'id': 'a',
        'title': 'درس',
        'date': '2026-11-19',
        'minutes': 1,
        'durationSeconds': 60,
        'done': false,
      }
    ], [
      session
    ], day: day, referenceNow: DateTime(2026, 11, 20));
    expect(result['actualSeconds'], 0);
    expect(result['invalidSessions'], 1);
  });
}
