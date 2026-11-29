import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_skills.dart';

Map<String, dynamic> item(String id, String type,
        {String title = '', bool archived = false}) =>
    {
      'id': id,
      'type': type,
      'title': title.isEmpty ? id : title,
      'archived': archived
    };

void main() {
  test(
      'application steps: 160 characters kept, 161 dropped, non-text and blank entries skipped',
      () {
    expect(AcademySkills.cleanSteps(['x' * 160, 'x' * 161]), ['x' * 160]);
    expect(AcademySkills.cleanSteps([42, null, '   ', 'خطوة']), ['خطوة']);
    final ten = AcademySkills.cleanSteps(
        [for (var i = 0; i < 10; i++) 'خطوة $i', 'زائد']);
    expect(ten.length, 10);
    expect(ten.last, 'خطوة 9');
    expect(AcademySkills.cleanSteps([]), isEmpty);
  });

  test(
      'mastery levels: thresholds 1 and 100 kept, 0, 101, text and decimal thresholds dropped',
      () {
    expect(
        AcademySkills.cleanLevels([
          {'title': 'أ', 'threshold': 1},
          {'title': 'ب', 'threshold': 100},
        ]),
        [
          {'title': 'أ', 'threshold': 1},
          {'title': 'ب', 'threshold': 100},
        ]);
    expect(
        AcademySkills.cleanLevels([
          {'title': 'أ', 'threshold': 0},
          {'title': 'ب', 'threshold': 101},
          {'title': 'ج', 'threshold': '40'},
          {'title': 'د', 'threshold': 40.0},
          'نص',
        ]),
        isEmpty);
  });

  test(
      'mastery level titles: 60 characters kept, 61 dropped, surrounding spaces trimmed',
      () {
    expect(
        AcademySkills.cleanLevels([
          {'title': 'س' * 60, 'threshold': 50}
        ]).length,
        1);
    expect(
        AcademySkills.cleanLevels([
          {'title': 'س' * 61, 'threshold': 50}
        ]),
        isEmpty);
    expect(
        AcademySkills.cleanLevels([
          {'title': '  أ  ', 'threshold': 10}
        ]).first['title'],
        'أ');
  });

  test('equal thresholds are kept by cleaning but reported by field validation',
      () {
    final levels = [
      {'title': 'أ', 'threshold': 40},
      {'title': 'ب', 'threshold': 40},
    ];
    expect(AcademySkills.cleanLevels(levels).length, 2);
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'masteryLevels': levels}),
        ['نسب مستويات الإتقان يجب أن تزيد باستمرار: S']);
  });

  test(
      'malformed level data is reported; an empty list is allowed until publishing',
      () {
    const message =
        'مستويات الإتقان غير صالحة (حتى 5، عنوان ونسبة من 1 إلى 100): S';
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'masteryLevels': 'x'}),
        [message]);
    expect(
        AcademySkills.fieldIssues({
          'id': 'S',
          'type': 'skill',
          'masteryLevels': [
            {'title': 'أ', 'threshold': 0},
          ]
        }),
        [message]);
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'masteryLevels': []}),
        isEmpty);
    expect(
        AcademySkills.publishIssues(
            {'id': 'S', 'type': 'skill', 'masteryLevels': []}),
        ['أضف مستوى إتقان واحداً على الأقل قبل نشر المهارة']);
  });

  test(
      'publishing counts only valid levels: a list of invalid levels is treated as empty',
      () {
    expect(
        AcademySkills.publishIssues({
          'id': 'S',
          'type': 'skill',
          'masteryLevels': [
            {'title': '', 'threshold': 50},
            {'title': 'أ', 'threshold': 0},
          ]
        }),
        ['أضف مستوى إتقان واحداً على الأقل قبل نشر المهارة']);
  });

  test(
      'unsorted levels: publishing uses the sorted last level, but field validation flags the stored order',
      () {
    final unsorted = {
      'id': 'S',
      'type': 'skill',
      'masteryLevels': [
        {'title': 'متقدم', 'threshold': 100},
        {'title': 'مبتدئ', 'threshold': 40},
      ]
    };
    expect(AcademySkills.publishIssues(unsorted), isEmpty);
    expect(AcademySkills.fieldIssues(unsorted),
        ['نسب مستويات الإتقان يجب أن تزيد باستمرار: S']);
  });

  test(
      'linked evidence: assessment id 80 characters accepted, 81 or a non-text value rejected',
      () {
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'linkedAssessmentId': 'a' * 80}),
        isEmpty);
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'linkedAssessmentId': 'a' * 81}),
        ['معرّف التقييم المرتبط غير صالح: S']);
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'linkedAssessmentId': 5}),
        ['معرّف التقييم المرتبط غير صالح: S']);
  });

  test(
      'linked projects: a duplicate id or a blank title makes the field invalid',
      () {
    const message =
        'المشاريع المرتبطة غير صالحة (حتى 10، معرّف فريد وعنوان لكل مشروع): S';
    expect(
        AcademySkills.fieldIssues({
          'id': 'S',
          'type': 'skill',
          'linkedProjects': [
            {'id': 'p1', 'title': 'أ'},
            {'id': 'p1', 'title': 'ب'},
          ]
        }),
        [message]);
    expect(
        AcademySkills.fieldIssues({
          'id': 'S',
          'type': 'skill',
          'linkedProjects': [
            {'id': 'p1', 'title': ''},
          ]
        }),
        [message]);
  });

  test(
      'projects: duplicates keep the first, id 80 and title 120 kept, 81 and 121 dropped, at most ten',
      () {
    expect(
        AcademySkills.cleanProjects([
          {'id': 'p1', 'title': 'أ'},
          {'id': 'p1', 'title': 'ب'},
          {'id': 'p2', 'title': 'ج'},
        ]),
        [
          {'id': 'p1', 'title': 'أ'},
          {'id': 'p2', 'title': 'ج'},
        ]);
    expect(
        AcademySkills.cleanProjects([
          {'id': 'i' * 80, 'title': 'ت' * 120}
        ]).length,
        1);
    expect(
        AcademySkills.cleanProjects([
          {'id': 'i' * 81, 'title': 'ت'}
        ]),
        isEmpty);
    expect(
        AcademySkills.cleanProjects([
          {'id': 'p', 'title': 'ت' * 121}
        ]),
        isEmpty);
    expect(
        AcademySkills.cleanProjects([
          for (var i = 0; i < 12; i++) {'id': 'p$i', 'title': 'م'}
        ]).length,
        10);
    expect(AcademySkills.cleanProjects('نص'), isEmpty);
  });

  test(
      'project lines: a title may contain the separator; a line without a title keeps an empty title',
      () {
    expect(AcademySkills.parseProjectLines('p1 | عنوان | فرعي\n\nبلا عنوان'), [
      {'id': 'p1', 'title': 'عنوان | فرعي'},
      {'id': 'بلا عنوان', 'title': ''},
    ]);
    expect(
        AcademySkills.projectLines([
          {'id': 'p1', 'title': 'أ'}
        ]),
        'p1 | أ');
  });

  test(
      'level lines: extra columns are ignored; a decimal or missing percentage stays null for validation',
      () {
    expect(AcademySkills.parseLevelLines('مبتدئ | 40 | زائد'), [
      {'title': 'مبتدئ', 'threshold': 40}
    ]);
    expect(AcademySkills.parseLevelLines('مبتدئ | 40.5'), [
      {'title': 'مبتدئ', 'threshold': null}
    ]);
    expect(AcademySkills.parseLevelLines('عنوان بلا فاصل'), [
      {'title': 'عنوان بلا فاصل', 'threshold': null}
    ]);
    expect(AcademySkills.parseLevelLines('  \n'), isEmpty);
  });

  test(
      'linked lessons: skills pointing at a skill are not lessons; order follows the node list',
      () {
    final nodes = <Map<String, dynamic>>[
      item('S1', 'skill', title: 'تحليل'),
      item('S2', 'skill', title: 'تركيب')..['linkedSkillId'] = 'S1',
      item('L5', 'lesson', title: 'درس هـ')..['linkedSkillId'] = 'S1',
      item('L2', 'lesson', title: 'درس ب')..['linkedSkillId'] = 'S1',
      {'id': 'L9', 'type': 'lesson', 'archived': false, 'linkedSkillId': 'S1'},
    ];
    expect(AcademySkills.linkedLessons('S1', nodes), [
      {'id': 'L5', 'title': 'درس هـ'},
      {'id': 'L2', 'title': 'درس ب'},
      {'id': 'L9', 'title': ''},
    ]);
    expect(AcademySkills.linkedLessons('S2', nodes), isEmpty);
  });

  test(
      'unknown linked projects: ids missing from saved projects, duplicates counted once',
      () {
    final raw = [
      {'id': 'p1', 'title': 'أ'},
      {'id': 'p9', 'title': 'ب'},
      {'id': 'p1', 'title': 'ج'},
    ];
    expect(AcademySkills.unknownProjects(raw, {'p1'}), ['p9']);
    expect(AcademySkills.unknownProjects(raw, {}), ['p1', 'p9']);
    expect(AcademySkills.unknownProjects(raw, {'p1', 'p9'}), isEmpty);
    expect(AcademySkills.unknownProjects('نص', {}), isEmpty);
  });

  test(
      'saving sorts level rows by threshold; invalid rows go last and stay reported',
      () {
    final typed =
        AcademySkills.parseLevelLines('متقدم | 100\nمبتدئ | 40\nبلا نسبة');
    final sorted = AcademySkills.sortLevelRows(typed);
    expect(sorted, [
      {'title': 'مبتدئ', 'threshold': 40},
      {'title': 'متقدم', 'threshold': 100},
      {'title': 'بلا نسبة', 'threshold': null},
    ]);
    final valid = AcademySkills.sortLevelRows([
      {'title': 'متقدم', 'threshold': 100},
      {'title': 'مبتدئ', 'threshold': 40},
    ]);
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'masteryLevels': valid}),
        isEmpty);
    expect(
        AcademySkills.publishIssues(
            {'id': 'S', 'type': 'skill', 'masteryLevels': valid}),
        isEmpty);
    expect(
        AcademySkills.fieldIssues(
            {'id': 'S', 'type': 'skill', 'masteryLevels': sorted}),
        ['مستويات الإتقان غير صالحة (حتى 5، عنوان ونسبة من 1 إلى 100): S']);
  });

  test(
      'dependencies: several prerequisites keep link order; a missing title falls back to the id',
      () {
    final nodes = <Map<String, dynamic>>[
      item('A', 'lesson', title: 'أ'),
      item('B', 'lesson', title: 'ب'),
      item('C', 'lesson', title: 'ج'),
    ];
    final links = [
      {'id': 'k1', 'beforeId': 'B', 'afterId': 'C'},
      {'id': 'k2', 'beforeId': 'A', 'afterId': 'C'},
      {'id': 'k3', 'beforeId': 'X', 'afterId': 'A'},
    ];
    final c = AcademySkills.dependencies('C', links, nodes);
    expect(c.requires, ['ب', 'أ']);
    expect(c.unlocks, isEmpty);
    final a = AcademySkills.dependencies('A', links, nodes);
    expect(a.requires, ['X']);
    expect(a.unlocks, ['ج']);
    final lonely = AcademySkills.dependencies('Z', links, nodes);
    expect(lonely.requires, isEmpty);
    expect(lonely.unlocks, isEmpty);
  });
}
