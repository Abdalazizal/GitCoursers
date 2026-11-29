import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/learning/lesson_progress.dart';
import 'package:smart_horizons_academy/core/learning/progress_enterprise_analytics.dart';

void main() {
  final nodes = <Map<String, dynamic>>[
    {'id': 'track', 'level': 2, 'title': 'مسار'},
    {'id': 'course', 'level': 3, 'title': 'دورة', 'parentId': 'track'},
    {'id': 'unit', 'level': 4, 'title': 'وحدة', 'parentId': 'course'},
    {'id': 'lesson', 'level': 5, 'title': 'درس', 'parentId': 'unit'},
  ];
  test('Idempotent repeated writes preserve evidence timestamps', () {
    final first =
        LessonProgress.update([], 'lesson', 2, now: DateTime.utc(2026, 11, 1));
    final again = LessonProgress.update(first, 'lesson', 2,
        now: DateTime.utc(2026, 11, 5));
    expect(again, first);
    expect((again.single['transitions'] as List).length, 1);
  });
  test('Out-of-order transition is rejected', () {
    final first =
        LessonProgress.update([], 'lesson', 1, now: DateTime.utc(2026, 11, 5));
    expect(
        () => LessonProgress.update(first, 'lesson', 2,
            now: DateTime.utc(2026, 11, 1)),
        throwsFormatException);
  });
  test('Duplicate historical events are rejected by validation', () {
    final rows =
        LessonProgress.update([], 'lesson', 1, now: DateTime.utc(2026, 11, 1));
    (rows.single['transitions'] as List).add(Map<String, dynamic>.from(
        (rows.single['transitions'] as List).first as Map));
    expect(LessonProgress.validate(rows), isNotEmpty);
  });
  test('Calendar-day plans include end date even at midnight', () {
    final result = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes,
        progress: [],
        plan: [
          {
            'id': 'p1',
            'nodeId': 'lesson',
            'title': 'تدريب',
            'date': '2026-11-05',
            'done': false
          }
        ],
        start: DateTime(2026, 11, 5),
        end: DateTime(2026, 11, 5),
        now: DateTime(2026, 11, 7));
    expect(result['planned'], 1);
    expect(result['overdue'], 1);
    expect((result['actionable'] as List).single['nodeId'], 'lesson');
  });
  test('Duplicate plan ids and invalid plan targets are surfaced', () {
    final result = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes,
        progress: [],
        plan: [
          {
            'id': 'same',
            'nodeId': 'track',
            'date': '2026-11-05',
            'done': false
          },
          {'id': 'same', 'nodeId': 'track', 'date': '2026-11-06', 'done': false}
        ],
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 30));
    expect(result['quality']['duplicatePlanIds'], 1);
    expect(result['quality']['invalidPlanTargets'], 2);
  });
  test('Repeated imported events counted once in analytics', () {
    final row =
        LessonProgress.update([], 'lesson', 1, now: DateTime.utc(2026, 11, 5))
            .single;
    final events = row['transitions'] as List;
    events.add(Map<String, dynamic>.from(events.first as Map));
    final result = ProgressEnterpriseAnalytics.analyze(
        nodes: nodes,
        progress: [row],
        plan: [],
        start: DateTime(2026, 11, 1),
        end: DateTime(2026, 11, 30));
    expect(result['transitions'], 1);
    expect(result['quality']['duplicateTransitions'], 1);
  });
}
