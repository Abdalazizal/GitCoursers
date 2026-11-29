import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_metric_evidence.dart';
import 'package:smart_horizons_academy/core/learning/learning_graph.dart';

/// Section 01 item 02 (مؤشرات الأداء): edge cases checked by hand.
void main() {
  HomeMetricEvidence byIdOf(List<HomeMetricEvidence> list, String id) =>
      list.firstWhere((m) => m.id == id);

  test('an empty source shows 0 / 0 and no percentage instead of a fake score',
      () {
    final metrics = HomeMetricEvidence.fromRecords(
        nodes: const [],
        progress: const [],
        tasks: const [],
        assessments: const [],
        focusHistory: const [],
        now: DateTime(2026, 11, 14));
    final lessons = byIdOf(metrics, 'lessons');
    final tasks = byIdOf(metrics, 'tasks');
    expect(lessons.display, '0 / 0');
    expect(lessons.percentage, isNull);
    expect(tasks.display, '0 / 0');
    expect(tasks.percentage, isNull);
  });

  test(
      'two of three lessons rounds to 67 percent and one of three to 33 percent',
      () {
    final two = HomeMetricEvidence.fromRecords(
        nodes: [
          {'id': 'a'},
          {'id': 'b'},
          {'id': 'c'}
        ],
        progress: [
          {'id': 'a', 'status': 2},
          {'id': 'b', 'status': 2}
        ],
        tasks: const [],
        assessments: const [],
        focusHistory: const [],
        now: DateTime(2026, 11, 14));
    expect(byIdOf(two, 'lessons').display, '2 / 3');
    expect(byIdOf(two, 'lessons').percentage, 67);

    final one = HomeMetricEvidence.fromRecords(
        nodes: [
          {'id': 'a'},
          {'id': 'b'},
          {'id': 'c'}
        ],
        progress: [
          {'id': 'a', 'status': 2}
        ],
        tasks: const [],
        assessments: const [],
        focusHistory: const [],
        now: DateTime(2026, 11, 14));
    expect(byIdOf(one, 'lessons').percentage, 33);
  });

  test('an unreadable lesson graph makes the lessons metric unavailable', () {
    final metrics = HomeMetricEvidence.fromRecords(
        nodes: [
          {'id': 'a'}
        ],
        progress: [
          {'id': 'a', 'status': 2}
        ],
        tasks: const [],
        assessments: const [],
        focusHistory: const [],
        unreadable: {
          LearningGraph.key
        },
        now: DateTime(2026, 11, 14));
    final lessons = byIdOf(metrics, 'lessons');
    expect(lessons.unavailable, isTrue);
    expect(lessons.display, 'غير متاح');
    expect(lessons.percentage, isNull);
  });

  test('overdue counts only valid past dates that are not done', () {
    final metrics = HomeMetricEvidence.fromRecords(
        nodes: const [],
        progress: const [],
        tasks: [
          {
            'id': 't1',
            'date': '2026-02-31',
            'done': false
          }, // impossible date: excluded
          {
            'id': 't2',
            'date': '2026-11-10',
            'done': false
          }, // past, not done: counted
          {
            'id': 't3',
            'date': '2026-11-12',
            'done': true
          }, // past but done: excluded
          {
            'id': 't4',
            'date': '2026-11-14',
            'done': false
          }, // due today: not overdue
        ],
        assessments: const [],
        focusHistory: const [],
        now: DateTime(2026, 11, 14));
    final overdue = byIdOf(metrics, 'overdue');
    expect(overdue.value, 1);
    expect(overdue.unavailable, isFalse);
  });
}
