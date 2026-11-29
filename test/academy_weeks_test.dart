import 'package:flutter_test/flutter_test.dart';
import 'package:smart_horizons_academy/core/academy/academy_curriculum.dart';
import 'package:smart_horizons_academy/core/academy/academy_weeks.dart';

Map<String, dynamic> node(String id, String type, String title,
        {String? parentId, int minutes = 30, bool archived = false}) =>
    {
      ...AcademyCurriculum.create(
          id: id,
          type: type,
          title: title,
          parentId: parentId,
          durationMinutes: minutes,
          now: DateTime.utc(2026, 11, 1)),
      'archived': archived
    };

void main() {
  final tree = [
    node('F', 'field', 'مجال'),
    node('D', 'discipline', 'تخصص', parentId: 'F'),
    node('T', 'track', 'مسار', parentId: 'D'),
    node('P', 'program', 'برنامج', parentId: 'T'),
    node('C', 'course', 'دورة', parentId: 'P'),
    node('U', 'unit', 'وحدة', parentId: 'C'),
    node('W1', 'week', 'أسبوع 1', parentId: 'U'),
    node('W2', 'week', 'أسبوع 2', parentId: 'U'),
    node('L1', 'lesson', 'درس أ', parentId: 'W1', minutes: 30),
    node('L2', 'lesson', 'درس ب', parentId: 'W1', minutes: 90),
    node('L3', 'lesson', 'درس مؤرشف',
        parentId: 'W1', minutes: 60, archived: true),
  ];
  Map<String, dynamic> at(String id) => tree.firstWhere((n) => n['id'] == id);

  test('learning minutes come from active lessons only', () {
    expect(AcademyWeeks.minutes('W1', tree), 120);
    expect(AcademyWeeks.minutes('W2', tree), 0);
  });

  test('the next week is the following sibling of the same unit', () {
    expect(AcademyWeeks.nextWeekId('W1', tree), 'W2');
    expect(AcademyWeeks.nextWeekId('W2', tree), isNull);
  });

  test(
      'a delayed week hands its unfinished lessons to the next week, keeping their IDs',
      () {
    final result = AcademyWeeks.redistribute(
        nodes: tree, links: [], delayedWeekId: 'W1', nextWeekId: 'W2');
    final byId = {for (final n in result.nodes) n['id']: n};
    expect(byId['L1']?['parentId'], 'W2');
    expect(byId['L2']?['parentId'], 'W2');
    expect(byId['L3']?['parentId'], 'W1');
    expect(AcademyCurriculum.validateAll(result.nodes, result.links), isEmpty);
  });

  test(
      'redistribution refuses when there is nothing to move or the weeks belong to different units',
      () {
    final onlyArchived = [
      for (final n in tree)
        if (n['id'] != 'L1' && n['id'] != 'L2') n
    ];
    expect(
        () => AcademyWeeks.redistribute(
            nodes: onlyArchived,
            links: [],
            delayedWeekId: 'W1',
            nextWeekId: 'W2'),
        throwsFormatException);
    final other = [
      ...tree,
      node('U2', 'unit', 'وحدة ثانية', parentId: 'C'),
      node('W9', 'week', 'أسبوع تاسع', parentId: 'U2')
    ];
    expect(
        () => AcademyWeeks.redistribute(
            nodes: other, links: [], delayedWeekId: 'W1', nextWeekId: 'W9'),
        throwsFormatException);
  });

  test('a week needs a lesson before publishing', () {
    expect(AcademyWeeks.publishIssues(at('W2'), tree),
        ['أضف درساً واحداً على الأقل قبل نشر الأسبوع']);
    expect(AcademyWeeks.publishIssues(at('W1'), tree), isEmpty);
  });

  test('weeks are optional: a unit with lessons directly under it stays valid',
      () {
    final direct = [
      for (final id in ['F', 'D', 'T', 'P', 'C', 'U']) at(id),
      node('L9', 'lesson', 'درس مباشر', parentId: 'U')
    ];
    expect(AcademyCurriculum.validateAll(direct, []), isEmpty);
  });

  test('target hours and points outside their limits are reported', () {
    final bad = {...at('W1'), 'targetHours': 101, 'achievementPoints': -1};
    expect(
        AcademyCurriculum.validateNodes([bad]),
        containsAll([
          'الهدف الزمني للأسبوع غير صالح: W1',
          'نقاط الأسبوع غير صالحة: W1'
        ]));
  });
}
