import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_course.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_program_seed.dart';

/// Course summary, outcome coverage and readiness, checked by hand on the sample course
/// (two units, six lessons of 30 minutes, each with an outcome).
void main() {
  final now = DateTime.utc(2026, 11, 16);
  const course = 'seed_program_basics_course';
  final nodes = AcademyProgramSeed.nodes(now: now);

  test(
      'the sample course counts two units, six lessons, 180 minutes and full outcome coverage',
      () {
    final s = AcademyCourse.summary(course, nodes);
    expect(s, {
      'units': 2,
      'lessons': 6,
      'minutes': 180,
      'seconds': 10800,
      'withOutcome': 6
    });
    expect(AcademyCourse.outcomePercent(s), 100);
    expect(AcademyCourse.readinessIssues(course, nodes), isEmpty);
  });

  test(
      'a lesson without an outcome lowers coverage, rounded down, and is reported before review',
      () {
    final changed = [
      for (final n in nodes)
        n['id'] == 'seed_program_basics_lesson_3' ? {...n, 'outcome': ''} : n,
    ];
    final s = AcademyCourse.summary(course, changed);
    expect(s['withOutcome'], 5);
    expect(AcademyCourse.outcomePercent(s), 83);
    expect(AcademyCourse.readinessIssues(course, changed),
        ['عدد الدروس بلا مخرجات تعلم: 1']);
  });

  test('an archived lesson leaves the counts, minutes and readiness', () {
    final archived = [
      for (final n in nodes)
        n['id'] == 'seed_program_basics_lesson_3'
            ? {...n, 'archived': true}
            : n,
    ];
    expect(AcademyCourse.summary(course, archived), {
      'units': 2,
      'lessons': 5,
      'minutes': 150,
      'seconds': 9000,
      'withOutcome': 5
    });
    expect(AcademyCourse.readinessIssues(course, archived), isEmpty);
  });

  test('a course with no lessons shows zero coverage and asks for a lesson',
      () {
    final withEmpty = [
      ...nodes,
      AcademyCurriculum.create(
          id: 'c_empty',
          type: 'course',
          title: 'فارغة',
          parentId: 'seed_program_basics',
          now: now),
    ];
    final s = AcademyCourse.summary('c_empty', withEmpty);
    expect(s['lessons'], 0);
    expect(AcademyCourse.outcomePercent(s), 0);
    expect(AcademyCourse.readinessIssues('c_empty', withEmpty),
        ['أضف درساً واحداً على الأقل قبل المراجعة']);
  });
}
