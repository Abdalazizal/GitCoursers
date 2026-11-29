import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/recommendation_study_windows.dart';
import 'package:smart_horizons_academy/core/home/home_recommendation_slots.dart';
import 'package:smart_horizons_academy/core/home/recommendation_outcomes.dart';

void main() {
  test('multiple intervals preserve the break and reject overlaps', () {
    final day = DateTime(2026, 11, 16);
    final raw = {
      '1': {
        'periods': [
          {'start': 480, 'end': 600},
          {'start': 660, 'end': 780}
        ]
      }
    };
    expect(RecommendationStudyWindows.periods(day, raw).length, 2);
    expect(
        RecommendationStudyWindows.normalize({
          '1': {
            'periods': [
              {'start': 480, 'end': 660},
              {'start': 600, 'end': 780}
            ]
          }
        }),
        isEmpty);
    expect(
        HomeRecommendationSlots.isAvailable(
            at: DateTime(2026, 11, 16, 10, 30),
            now: DateTime(2026, 11, 16, 7),
            durationSeconds: 1800,
            tasks: [],
            weekdayWindows: raw),
        isFalse);
    expect(
        HomeRecommendationSlots.isAvailable(
            at: DateTime(2026, 11, 16, 11, 30),
            now: DateTime(2026, 11, 16, 7),
            durationSeconds: 1800,
            tasks: [],
            weekdayWindows: raw),
        isTrue);
  });

  test('date-specific rest overrides weekly schedule', () {
    final day = DateTime(2026, 11, 16);
    expect(
        RecommendationStudyWindows.periods(day, null,
            exceptions: {'2026-11-16': 'off'}),
        isEmpty);
    expect(
        RecommendationStudyWindows.periods(day, null, exceptions: {
          '2026-11-16': {
            'periods': [
              {'start': 1000, 'end': 1100}
            ]
          }
        }).single['start'],
        1000);
  });

  test('weekly and monthly summaries count decisions and observed completions',
      () {
    final decisions = [
      {'action': 'accepted', 'key': 'lesson:a', 'at': '2026-11-16T10:00:00Z'},
      {'action': 'dismissed', 'key': 'lesson:b', 'at': '2026-11-17T10:00:00Z'},
    ];
    final tasks = [
      {
        'source': 'home_recommendation',
        'nodeId': 'a',
        'date': '2026-11-16',
        'done': true
      }
    ];
    final rows = RecommendationOutcomes.periods(
        decisions, tasks, DateTime(2026, 11, 19),
        count: 1);
    expect(rows.single['completed'], 1);
    expect(RecommendationOutcomes.completionRatio(tasks), 1);
    expect(RecommendationOutcomes.csv(rows), startsWith('\uFEFF'));
  });

  test('adaptive ranking is bounded and does not mutate source', () {
    final rows = [
      {'id': 'a', 'score': 80},
      {'id': 'b', 'score': 90}
    ];
    final tasks = List.generate(3,
        (i) => {'source': 'home_recommendation', 'nodeId': 'a', 'done': true});
    final ranked = RecommendationOutcomes.adaptiveRank(rows, tasks);
    expect(ranked.first['id'], 'a');
    expect(rows.first['score'], 80);
  });
}
