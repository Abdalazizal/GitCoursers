import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_program_seed.dart';
import 'package:smart_horizons_academy/core/academy/academy_weeks.dart';

/// Section 02 item 07 (الأسابيع): next-week and redistribution edges on the sample curriculum.
/// Two weeks w1 and w2 sit under the sample unit; lessons 1 and 2 are drafts in w1,
/// lesson 3 is archived in w1.
void main() {
  final now = DateTime.utc(2026, 11, 16);
  const unit = 'seed_program_basics_unit';
  final links = AcademyProgramSeed.links();

  List<Map<String, dynamic>> weeksSetup() {
    final base = AcademyProgramSeed.nodes(now: now);
    final w1 = AcademyCurriculum.create(
        id: 'w1',
        type: 'week',
        title: 'الأسبوع الأول',
        parentId: unit,
        now: now)
      ..['sortOrder'] = 0;
    final w2 = AcademyCurriculum.create(
        id: 'w2',
        type: 'week',
        title: 'الأسبوع الثاني',
        parentId: unit,
        now: now)
      ..['sortOrder'] = 1;
    // Each base node appears once (remapped below); spreading `base` here as
    // well duplicated every id and was rejected by the validator.
    return [
      w1,
      w2,
      for (final n in base)
        if (n['id'] == 'seed_program_basics_lesson_1' ||
            n['id'] == 'seed_program_basics_lesson_2')
          {...n, 'parentId': 'w1'}
        else if (n['id'] == 'seed_program_basics_lesson_3')
          {...n, 'parentId': 'w1', 'archived': true}
        else
          n,
    ];
  }

  test('the next week is the following live sibling and the last week has none',
      () {
    final nodes = [
      AcademyCurriculum.create(
          id: 'a', type: 'week', title: 'أ', parentId: unit, now: now)
        ..['sortOrder'] = 0,
      AcademyCurriculum.create(
          id: 'b', type: 'week', title: 'ب', parentId: unit, now: now)
        ..['sortOrder'] = 1
        ..['archived'] = true,
      AcademyCurriculum.create(
          id: 'c', type: 'week', title: 'ج', parentId: unit, now: now)
        ..['sortOrder'] = 2,
    ];
    expect(AcademyWeeks.nextWeekId('a', nodes), 'c');
    expect(AcademyWeeks.nextWeekId('c', nodes), isNull);
    expect(AcademyWeeks.nextWeekId('missing', nodes), isNull);
  });

  test(
      'redistribution moves the live drafts and leaves the archived lesson in its week',
      () {
    final result = AcademyWeeks.redistribute(
        nodes: weeksSetup(),
        links: links,
        delayedWeekId: 'w1',
        nextWeekId: 'w2',
        now: now);
    String parentOf(String id) =>
        result.nodes.firstWhere((n) => n['id'] == id)['parentId'].toString();
    expect(parentOf('seed_program_basics_lesson_1'), 'w2');
    expect(parentOf('seed_program_basics_lesson_2'), 'w2');
    expect(parentOf('seed_program_basics_lesson_3'), 'w1');
    expect(result.links.length, links.length);
  });

  test(
      'redistribution to the same week is refused, and the field limits are enforced',
      () {
    expect(
        () => AcademyWeeks.redistribute(
            nodes: weeksSetup(),
            links: links,
            delayedWeekId: 'w1',
            nextWeekId: 'w1',
            now: now),
        throwsFormatException);

    expect(
        AcademyWeeks.fieldIssues(
            {'id': 'w1', 'type': 'week', 'targetHours': 100}),
        isEmpty);
    expect(
        AcademyWeeks.fieldIssues(
            {'id': 'w1', 'type': 'week', 'targetHours': 101}),
        ['الهدف الزمني للأسبوع غير صالح: w1']);
    expect(
        AcademyWeeks.fieldIssues(
            {'id': 'w1', 'type': 'week', 'achievementPoints': -1}),
        ['نقاط الأسبوع غير صالحة: w1']);
  });
}
