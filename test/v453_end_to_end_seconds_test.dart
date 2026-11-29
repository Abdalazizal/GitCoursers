import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_activity_view.dart';
import 'package:smart_horizons_academy/core/home/home_intelligence.dart';
import 'package:smart_horizons_academy/core/home/home_task_actions.dart';
import 'package:smart_horizons_academy/core/learning/study_duration.dart';
import 'package:smart_horizons_academy/core/learning/study_plan.dart';
import 'package:smart_horizons_academy/core/learning/study_planner.dart';

void main() {
  final date = DateTime(2026, 11, 18);
  test('exact task edit, split, and summary preserve every second', () {
    final source = <Map<String, dynamic>>[
      {
        'id': 'a',
        'nodeId': 'manual:a',
        'title': 'درس',
        'date': '2026-11-18',
        'minutes': 3,
        'durationSeconds': 125,
        'done': false,
      }
    ];
    final edited = HomeTaskActions.edit(source, 'a',
        title: 'درس جديد', minutes: 3, durationSeconds: 125, date: date);
    final split = HomeTaskActions.split(edited, 'a',
        newId: 'b', firstMinutes: 1, firstSeconds: 61);
    expect(split.map((row) => StudyDuration.seconds(row)).toList(), [61, 64]);
    expect(StudyPlan.summary(split)['durationSeconds'], 125);
    expect(StudyPlan.validate(split), isEmpty);
    expect(source.single['durationSeconds'], 125);
  });

  test('coaching budget, generated sessions and gaps use exact seconds', () {
    final blocks = HomeIntelligence.sessionPlan([
      {
        'type': 'task',
        'id': 'a',
        'title': 'أ',
        'minutes': 2,
        'durationSeconds': 75
      },
      {'type': 'lesson', 'id': 'b', 'title': 'ب', 'minutes': 1},
    ], availableMinutes: 3, availableSeconds: 100);
    expect(blocks.map((e) => e['blockSeconds']).toList(), [75, 25]);
    final sessions = HomeIntelligence.calendarDraft(
        [], blocks, DateTime(2026, 11, 18, 9),
        breakSeconds: 7);
    expect(sessions.map((e) => e['durationSeconds']).toList(), [75, 25]);
    expect(DateTime.parse(sessions.last['startsAt'] as String),
        DateTime(2026, 11, 18, 9, 1, 22));
    expect(sessions.every(StudyPlanner.validSession), isTrue);
  });

  test('focus seconds retain a partial minute', () {
    final now = DateTime(2026, 11, 18, 12);
    final focus = <Map<String, dynamic>>[
      {
        'seconds': 75,
        'endedAt': now.toIso8601String(),
      }
    ];
    expect(HomeActivityView.focusSecondsOn(focus, now), 75);
    expect(HomeActivityView.focusMinutesOn(focus, now), 1);
    expect(StudyDuration.label(HomeActivityView.focusSecondsOn(focus, now)),
        '1 دقيقة و15 ثانية');
  });
}
