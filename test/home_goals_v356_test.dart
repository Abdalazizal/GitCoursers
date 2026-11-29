import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/home/home_goals.dart';

void main() {
  final now = DateTime(2026, 11, 13, 12);
  test('goal validation rejects bad dates, duplicates and unknown metrics', () {
    final goal = HomeGoals.add([],
        id: 'g1',
        title: 'أكمل مهامي',
        metric: 'tasks',
        target: 5,
        start: DateTime(2026, 11, 10),
        due: DateTime(2026, 11, 20));
    expect(HomeGoals.validate(goal), isEmpty);
    expect(
        () => HomeGoals.add(goal,
            id: 'g1',
            title: 'مكرر',
            metric: 'tasks',
            target: 1,
            start: now,
            due: now),
        throwsFormatException);
    expect(
        () => HomeGoals.add([],
            id: 'x',
            title: 'خاطئ',
            metric: 'invalid',
            target: 1,
            start: now,
            due: now),
        throwsFormatException);
    expect(
        () => HomeGoals.add([],
            id: 'x',
            title: 'خاطئ',
            metric: 'tasks',
            target: 1,
            start: DateTime(2026, 11, 21),
            due: now),
        throwsFormatException);
  });
  test(
      'goal progress based on timestamped events only and never changes source',
      () {
    final goal = HomeGoals.add([],
            id: 'g1',
            title: 'الدراسة',
            metric: 'tasks',
            target: 3,
            start: DateTime(2026, 11, 10),
            due: DateTime(2026, 11, 15))
        .single;
    final tasks = <Map<String, dynamic>>[
      {'id': 'a', 'done': true, 'completedAt': '2026-11-12T12:00:00'},
      {'id': 'b', 'done': true}, // No timestamp; must not be invented.
      {'id': 'c', 'done': true, 'completedAt': '2026-11-08T12:00:00'},
      {'id': 'd', 'done': false, 'completedAt': '2026-11-12T12:00:00'},
    ];
    final measure = HomeGoals.measure(goal,
        tasks: tasks, progress: [], focus: [], assessments: [], now: now);
    expect(measure['current'], 1);
    expect(measure['remaining'], 2);
    expect(measure['ratio'], closeTo(1 / 3, .001));
    expect(
        measure['atRisk'], isTrue); // 1 completion in 4 elapsed days, 6 total.
    expect(tasks.length, 4);
  });
  test('focus minutes sum actual seconds and archived goal remains valid', () {
    final goal = HomeGoals.add([],
            id: 'f',
            title: 'وقت دراسة',
            metric: 'focus_minutes',
            target: 10,
            start: DateTime(2026, 11, 11),
            due: DateTime(2026, 11, 13))
        .single;
    final result = HomeGoals.measure(goal,
        tasks: [],
        progress: [],
        assessments: [],
        now: now,
        focus: [
          {'seconds': 120, 'endedAt': '2026-11-11T12:00:00'},
          {'seconds': 180, 'endedAt': '2026-11-13T12:00:00'},
          {'seconds': 10000, 'endedAt': '2026-11-01T12:00:00'},
        ]);
    expect(result['current'], 5);
    expect(HomeGoals.archive([goal], 'f', true).single['archived'], true);
  });
}
