import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_skills.dart';

Map<String, dynamic> node(String id, String type,
    {String title = '',
    bool archived = false,
    Object? levels,
    Object? steps,
    String? linkedSkillId}) {
  final item = <String, dynamic>{
    'id': id,
    'type': type,
    'title': title.isEmpty ? id : title,
    'archived': archived
  };
  if (levels != null) item['masteryLevels'] = levels;
  if (steps != null) item['applicationSteps'] = steps;
  if (linkedSkillId != null) item['linkedSkillId'] = linkedSkillId;
  return item;
}

void main() {
  test('application steps keep non-empty trimmed lines up to the limits', () {
    expect(AcademySkills.cleanSteps(['  خطوة 1 ', '', 'x' * 161, 'خطوة 2']),
        ['خطوة 1', 'خطوة 2']);
    expect(
        AcademySkills.cleanSteps([for (var i = 0; i < 12; i++) 'خطوة $i'])
            .length,
        10);
    expect(AcademySkills.cleanSteps('نص'), isEmpty);
  });

  test('mastery levels are cleaned, sorted by threshold, and capped at five',
      () {
    final cleaned = AcademySkills.cleanLevels([
      {'title': 'متقدم', 'threshold': 100},
      {'title': 'مبتدئ', 'threshold': 40},
      {'title': '', 'threshold': 10},
      {'title': 'متوسط', 'threshold': 70},
    ]);
    expect(cleaned, [
      {'title': 'مبتدئ', 'threshold': 40},
      {'title': 'متوسط', 'threshold': 70},
      {'title': 'متقدم', 'threshold': 100},
    ]);
    expect(
        AcademySkills.cleanLevels([
          for (var i = 1; i <= 6; i++) {'title': 'م$i', 'threshold': i * 10}
        ]).length,
        5);
  });

  test(
      'a level line without a valid percentage is kept so validation can report it',
      () {
    final rows = AcademySkills.parseLevelLines(
        'مبتدئ | 40\nمتقدم | 100\nبلا نسبة\nخطأ | abc');
    expect(rows, [
      {'title': 'مبتدئ', 'threshold': 40},
      {'title': 'متقدم', 'threshold': 100},
      {'title': 'بلا نسبة', 'threshold': null},
      {'title': 'خطأ', 'threshold': null},
    ]);
    expect(
        AcademySkills.fieldIssues(node('S', 'skill', levels: rows)).length, 1);
    expect(AcademySkills.levelLines(rows.take(2).toList()),
        'مبتدئ | 40\nمتقدم | 100');
  });

  test(
      'field issues: too many steps, repeated thresholds, and a non-skill is ignored',
      () {
    expect(
        AcademySkills.fieldIssues(
                node('S', 'skill', steps: List.filled(11, 'خطوة')))
            .length,
        1);
    expect(
        AcademySkills.fieldIssues(node('S', 'skill', levels: [
          {'title': 'أ', 'threshold': 40},
          {'title': 'ب', 'threshold': 40},
        ])),
        ['نسب مستويات الإتقان يجب أن تزيد باستمرار: S']);
    expect(
        AcademySkills.fieldIssues(node('S', 'skill', levels: [
          {'title': 'أ', 'threshold': 40},
          {'title': 'ب', 'threshold': 70},
        ])),
        isEmpty);
    expect(
        AcademySkills.fieldIssues(
            node('F', 'field', steps: List.filled(50, 'x'))),
        isEmpty);
  });

  test(
      'publishing a skill needs at least one level, and the last level must reach 100',
      () {
    expect(AcademySkills.publishIssues(node('S', 'skill')),
        ['أضف مستوى إتقان واحداً على الأقل قبل نشر المهارة']);
    expect(
        AcademySkills.publishIssues(node('S', 'skill', levels: [
          {'title': 'أ', 'threshold': 40},
          {'title': 'ب', 'threshold': 90},
        ])),
        ['يجب أن ينتهي آخر مستوى إتقان عند 100%']);
    expect(
        AcademySkills.publishIssues(node('S', 'skill', levels: [
          {'title': 'أ', 'threshold': 40},
          {'title': 'ب', 'threshold': 100},
        ])),
        isEmpty);
    expect(AcademySkills.publishIssues(node('L', 'lesson')), isEmpty);
  });

  test('linked lessons list only live lessons that point at this skill', () {
    final nodes = [
      node('S1', 'skill', title: 'تحليل'),
      node('L1', 'lesson', title: 'درس أ', linkedSkillId: 'S1'),
      node('L2', 'lesson', title: 'درس ب'),
      node('L3', 'lesson', title: 'درس ج', archived: true, linkedSkillId: 'S1'),
    ];
    expect(AcademySkills.linkedLessons('S1', nodes), [
      {'id': 'L1', 'title': 'درس أ'}
    ]);
  });

  test('dependencies show what a node requires and what it unlocks', () {
    final nodes = [
      node('A', 'lesson', title: 'أ'),
      node('B', 'lesson', title: 'ب'),
      node('C', 'lesson', title: 'ج'),
    ];
    final links = [
      {'id': 'k1', 'beforeId': 'A', 'afterId': 'B'},
      {'id': 'k2', 'beforeId': 'B', 'afterId': 'C'},
    ];
    final b = AcademySkills.dependencies('B', links, nodes);
    expect(b.requires, ['أ']);
    expect(b.unlocks, ['ج']);
    final a = AcademySkills.dependencies('A', links, nodes);
    expect(a.requires, isEmpty);
    expect(a.unlocks, ['ب']);
  });
}
